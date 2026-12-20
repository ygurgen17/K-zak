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
var _t := 0.0
var _legs: Array[Node3D] = []
var _tail: Node3D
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
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.55, 0.36, 0.2)
	var light := StandardMaterial3D.new()
	light.albedo_color = Color(0.92, 0.85, 0.75)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.08, 0.06)
	var body := _box(Vector3(0.38, 0.36, 0.85), fur)
	body.position = Vector3(0, 0.58, 0)
	add_child(body)
	var chest := _box(Vector3(0.3, 0.2, 0.3), light)
	chest.position = Vector3(0, 0.5, 0.35)
	add_child(chest)
	var head := _box(Vector3(0.3, 0.3, 0.34), fur)
	head.position = Vector3(0, 0.88, 0.5)
	add_child(head)
	var snout := _box(Vector3(0.18, 0.14, 0.2), light)
	snout.position = Vector3(0, 0.82, 0.72)
	add_child(snout)
	var nose := _box(Vector3(0.08, 0.06, 0.05), dark)
	nose.position = Vector3(0, 0.86, 0.83)
	add_child(nose)
	for sx in [-0.1, 0.1]:
		var ear := _box(Vector3(0.08, 0.14, 0.06), dark)
		ear.position = Vector3(sx, 1.07, 0.45)
		add_child(ear)
	for lx in [-0.13, 0.13]:
		for lz in [-0.3, 0.3]:
			var pivot := Node3D.new()
			pivot.position = Vector3(lx, 0.45, lz)
			add_child(pivot)
			var leg := _box(Vector3(0.1, 0.45, 0.1), fur)
			leg.position = Vector3(0, -0.22, 0)
			pivot.add_child(leg)
			_legs.append(pivot)
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.7, -0.42)
	add_child(_tail)
	var tail := _box(Vector3(0.07, 0.07, 0.35), fur)
	tail.position = Vector3(0, 0.08, -0.15)
	tail.rotation.x = -0.6
	_tail.add_child(tail)
	var tag := Label3D.new()
	tag.text = "KARABAŞ"
	tag.font_size = 40
	tag.pixel_size = 0.006
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0, 1.4, 0)
	tag.modulate = Color(1, 1, 1, 0.8)
	add_child(tag)


static func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	m.mesh = bm
	return m


## Oyuncunun yanında, biraz arkasında durulacak nokta.
func _follow_point() -> Vector3:
	var p := player.physics.pos
	var fwd := player.physics.forward_flat()
	var side := fwd.cross(Vector3.UP).normalized()
	return p - fwd * 3.0 + side * 2.2


func _physics_process(delta: float) -> void:
	if not active or player == null or player.inside:
		return
	_t += delta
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
	var run := clampf(hv.length() / 8.0, 0.0, 1.0)
	for i in _legs.size():
		_legs[i].rotation.x = sin(_t * 14.0 + (PI if i % 3 == 0 else 0.0)) * 0.7 * run
	_tail.rotation.y = sin(_t * 9.0) * 0.5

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
