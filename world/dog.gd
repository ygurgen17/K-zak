class_name Dog
extends Node3D
## Köpek arkadaş: oyuncunun yanında koşar, tehlikeyi havlayarak haber
## verir, ara sıra eşya bulur ve saldıran hayvanı ısırır.

const WARN_RANGE := 50.0
const BITE_RANGE := 4.5
const FETCH_EVERY := 55.0

var terrain: TerrainGen
var player: Player
var wildlife: Wildlife
var active := true

var _vel := Vector3.ZERO
var _warn_cd := 2.0
var _bite_cd := 0.0
var _fetch_t := 30.0
var _rig: Quadruped
var _rng := RandomNumberGenerator.new()
## İstatistik (test için)
var bites := 0
var warnings := 0
var fetched := 0


func setup(p_terrain: TerrainGen, p_player: Player, p_wildlife: Wildlife) -> void:
	terrain = p_terrain
	player = p_player
	wildlife = p_wildlife
	_rng.randomize()
	_build()
	position = _follow_point()


func _build() -> void:
	_rig = Quadruped.new()
	add_child(_rig)
	_rig.build("dog", terrain)
	var tag := Label3D.new()
	tag.text = "KARABAŞ"
	tag.font_size = 40
	tag.pixel_size = 0.006
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0, 1.3, 0)
	tag.modulate = Color(1, 1, 1, 0.8)
	add_child(tag)


## Oyuncunun yanında, biraz arkasında durulacak nokta.
func _follow_point() -> Vector3:
	var p := player.physics.pos
	var fwd := player.physics.forward_flat()
	var side := fwd.cross(Vector3.UP).normalized()
	return p - fwd * 3.0 + side * 2.2


func _physics_process(delta: float) -> void:
	if not active or player == null or player.inside:
		return
	var target := _follow_point()
	var to := Vector3(target.x - position.x, 0, target.z - position.z)
	var dist := to.length()
	if dist > 45.0:
		# Çok geride kaldı: yakına koşup yetişir.
		position = target
		_vel = Vector3.ZERO
	else:
		var want_speed := clampf(dist * 2.2, 0.0, maxf(player.physics.speed() + 6.0, 9.0))
		var want := to.normalized() * want_speed if dist > 0.3 else Vector3.ZERO
		_vel = _vel.lerp(want, clampf(delta * 5.0, 0.0, 1.0))
		position += _vel * delta
	position.y = terrain.height(position.x, position.z)
	var hv := Vector2(_vel.x, _vel.z)
	if hv.length() > 0.4:
		rotation.y = lerp_angle(rotation.y, atan2(hv.x, hv.y), clampf(delta * 8.0, 0.0, 1.0))
	_rig.update(delta, _vel, null, Profile.graphics > 0)

	_warn_cd -= delta
	_bite_cd -= delta
	_fetch_t -= delta
	if wildlife:
		_guard()
	if _fetch_t <= 0.0:
		_fetch_t = FETCH_EVERY * _rng.randf_range(0.8, 1.3)
		_fetch()


func _is_hostile(a: Animal) -> bool:
	return a.kind in [Animal.Kind.WOLF, Animal.Kind.BEAR, Animal.Kind.BOAR]


## Tehlikeyi havlayarak haber verir; yakına gelen saldırganı ısırır.
func _guard() -> void:
	var pp := player.physics.pos
	for a in wildlife.animals:
		if not is_instance_valid(a) or a.is_dead() or not _is_hostile(a):
			continue
		var d := Vector2(a.position.x - pp.x, a.position.z - pp.z).length()
		if _warn_cd <= 0.0 and d < WARN_RANGE and a.position.z > pp.z - 10.0:
			_warn_cd = 14.0
			warnings += 1
			Sfx.play_at("bark", global_position, -2.0)
			var nm: String = {Animal.Kind.WOLF: "Kurt", Animal.Kind.BEAR: "Ayı", Animal.Kind.BOAR: "Yaban domuzu"}[a.kind]
			EventBus.message.emit("Karabaş havlıyor: %s yakında! (%d m)" % [nm, int(d)])
		var dd := Vector2(a.position.x - position.x, a.position.z - position.z).length()
		if _bite_cd <= 0.0 and a.state == "chase" and (dd < BITE_RANGE or d < BITE_RANGE):
			_bite_cd = 1.6
			bites += 1
			position = a.position.lerp(position, 0.6)
			Sfx.play_at("bite", global_position, -3.0)
			a.take_hit(1, position)
	for h in wildlife.hunters:
		if not is_instance_valid(h) or h.is_dead():
			continue
		var d := Vector2(h.position.x - pp.x, h.position.z - pp.z).length()
		if _warn_cd <= 0.0 and d < WARN_RANGE and h.position.z > pp.z:
			_warn_cd = 14.0
			warnings += 1
			Sfx.play_at("bark", global_position, -2.0)
			EventBus.message.emit("Karabaş havlıyor: ileride kaçak avcı var! (%d m)" % int(d))


## Ara sıra karda bir şey bulup getirir.
func _fetch() -> void:
	var roll := _rng.randf()
	var item := ""
	if roll < 0.3:
		item = ItemDB.WOOD
	elif roll < 0.55:
		item = ItemDB.FOOD
	elif roll < 0.7:
		item = ItemDB.WATER
	elif roll < 0.78:
		item = ItemDB.BANDAGE
	if item != "" and Profile.can_carry(item):
		player.inventory.add(item, 1)
		EventBus.message.emit("Karabaş bir şey buldu: %s" % ItemDB.display_name(item))
	else:
		var g := _rng.randi_range(5, 15)
		Profile.add_gold(g)
		EventBus.message.emit("Karabaş karda %d altın buldu!" % g)
	fetched += 1
	Sfx.play_at("bark", global_position, -6.0)
