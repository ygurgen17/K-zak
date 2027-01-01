class_name Yeti
extends Node3D
## Kaçış bölümünün canavarı. Oyuncuyu arkadan kovalar; silah işlemez.
## Hızı mesafeye göre ayarlanır: uzaktaysa yetişir, yakındayken oyuncu
## iyi kayarsa kaçabilir. Yakalarsa ağır hasar verir, kısa süre sersemler.
## Kulübeye ve ateşe yaklaşmaz.

const BASE_SPEED := 12.5      ## ~45 km/sa
const MIN_SPEED := 11.0
const MAX_SPEED := 22.0
const CATCH_RANGE := 2.6
const CATCH_DAMAGE := 35.0
const SAFE_KEEP := 40.0

var terrain: TerrainGen
var player: Player
var active := false
var distance := 999.0
## Boss: kapanla sersemletilir, sersemken vurulur. Can 6.
var boss := false
var speed_mult := 1.0
var hp := 6
var defeated := false
signal boss_defeated
var _stun := 0.0
var _roar_t := 6.0
var _body: Humanoid


func setup(p_terrain: TerrainGen, p_player: Player, start: Vector3) -> void:
	terrain = p_terrain
	player = p_player
	position = start
	_build()


func is_stunned() -> bool:
	return _stun > 0.0


## Boss: yalnızca sersemken silah işler.
func take_hit() -> bool:
	if not boss or _stun <= 0.0 or defeated:
		return false
	_hurt("Yeti'ye vurdun!")
	return true


func _hurt(msg: String) -> void:
	hp -= 1
	Sfx.play("roar", 6.0)
	if hp <= 0:
		defeated = true
		active = false
		EventBus.message.emit("YETİ YENİLDİ!")
		Sfx.vibrate(500)
		boss_defeated.emit()
	else:
		EventBus.message.emit("%s  (Yeti can: %d)" % [msg, hp])


## Mesafeye göre hız: 60 m'de taban hız, uzaklaştıkça yetişir.
static func speed_for(dist: float) -> float:
	return clampf(BASE_SPEED + (dist - 60.0) * 0.05, MIN_SPEED, MAX_SPEED)


func _physics_process(delta: float) -> void:
	if defeated:
		rotation.z = lerpf(rotation.z, PI * 0.5, 0.05)
		return
	if not active or player == null:
		return
	if boss:
		for n in get_tree().get_nodes_in_group("trap"):
			var t := n as Trap
			if t and t.armed and Vector2(t.global_position.x - position.x, t.global_position.z - position.z).length() < 1.6:
				t.spring()
				_stun = 4.0
				_hurt("Yeti kapana kısıldı! Şimdi VUR!")
	var pp := player.physics.pos
	var to := Vector2(pp.x - position.x, pp.z - position.z)
	distance = to.length()
	_stun -= delta
	_roar_t -= delta
	if _roar_t <= 0.0:
		_roar_t = randf_range(6.0, 10.0)
		Sfx.play_at("roar", global_position, 6.0)

	var safe := Cabin.nearest_in_range(get_tree(), pp, Cabin.SAFE_RANGE) != null \
		or Campfire.nearest_in_range(get_tree(), pp) != null
	var spd := 0.0
	if _stun <= 0.0 and not player.health.is_dead:
		spd = speed_for(distance) * speed_mult
		if safe and distance < SAFE_KEEP:
			spd = 0.0  # Kulübe / ateş başında bekler
	var step := to.normalized() * spd * delta if distance > 0.01 else Vector2.ZERO
	position.x += step.x
	position.z += step.y
	position.y = terrain.height(position.x, position.z)
	if spd > 0.5:
		rotation.y = atan2(to.x, to.y)
	_animate(delta, spd)

	if distance < CATCH_RANGE and _stun <= 0.0 and not player.health.is_dead and not safe:
		_stun = 2.5
		player.health.damage(CATCH_DAMAGE, "yeti")
		if player.mounted:
			player.knock_down("Yeti seni yakaladı!", 0.0)
		else:
			EventBus.message.emit("Yeti seni yakaladı!")
		Sfx.play("roar", 4.0)
		# Yakaladıktan sonra geri sıçrar: oyuncuya kaçma şansı.
		var back := -to.normalized() * 25.0
		position.x += back.x
		position.z += back.y


## Yürüyüş IK: dev ayaklar karda iz bırakır gibi yere basar.
func _animate(delta: float, spd: float) -> void:
	_body.walk(delta, spd, terrain.height)


func _build() -> void:
	_body = Humanoid.new()
	_body.scale = Vector3.ONE * 2.3
	add_child(_body)
	_body.build({"fur": true, "skin": Color(0.88, 0.9, 0.95)})
	var face := ModelKit.pbr("skin", Color(0.35, 0.38, 0.48))
	ModelKit.part(_body.head, ModelKit.ellipsoid(Vector3(0.075, 0.07, 0.03)), face, Vector3(0, 0.09, 0.1))
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(1.0, 0.3, 0.2)
	eye.emission_enabled = true
	eye.emission = Color(1.0, 0.2, 0.1)
	eye.emission_energy_multiplier = 3.0
	for x in [-0.03, 0.03]:
		ModelKit.part(_body.head, ModelKit.ellipsoid(Vector3(0.014, 0.01, 0.01)), eye, Vector3(x, 0.12, 0.125))
