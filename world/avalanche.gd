class_name Avalanche
extends Node3D
## Çığ: belirli noktaları geçince arkadan kopar ve kovalar.
## Yakalarsa ağır hasar ve düşme. Bir süre sonra durulur.

const SPEED := 17.0          ## ~61 km/sa
const START_BEHIND := 70.0
const DURATION := 18.0
const CATCH_DAMAGE := 45.0

var terrain: TerrainGen
var player: Player
## Tetik noktaları (z).
var triggers: Array[float] = []
var active := false
var distance := 999.0

var _next := 0
var _left := 0.0
var _z := 0.0
var _wall: MeshInstance3D
var _dust: CPUParticles3D
var _rumble_t := 0.0


func setup(p_terrain: TerrainGen, p_player: Player, p_triggers: Array[float]) -> void:
	terrain = p_terrain
	player = p_player
	triggers = p_triggers
	_build()
	visible = false


func trigger_now() -> void:
	active = true
	_left = DURATION
	_z = player.physics.pos.z - START_BEHIND
	visible = true
	EventBus.message.emit("ÇIĞ! KAÇ!")
	EventBus.hint.emit("avalanche", "Çığ arkanda! GAZ ver, yavaşlama")
	Sfx.play("roar", 6.0, 0.0)
	Sfx.vibrate(400)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var pz := player.physics.pos.z
	if not active:
		if _next < triggers.size() and pz > triggers[_next]:
			_next += 1
			trigger_now()
		return
	_left -= delta
	_z += SPEED * delta
	distance = pz - _z
	var cx := terrain.center_x(_z)
	position = Vector3(cx, terrain.height(cx, _z), _z)
	_rumble_t -= delta
	if _rumble_t <= 0.0:
		_rumble_t = 1.2
		Sfx.play("land", 2.0, 0.3)
	if distance < 2.0 and not player.health.is_dead:
		player.health.damage(CATCH_DAMAGE, "avalanche")
		if player.mounted:
			player.knock_down("Çığ seni yuttu!", 0.0)
		_end()
	elif _left <= 0.0:
		_end()
		EventBus.message.emit("Çığdan kurtuldun!")


func _end() -> void:
	active = false
	visible = false


func _build() -> void:
	_wall = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(220.0, 14.0, 10.0)
	_wall.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.97, 1.0, 0.92)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	_wall.material_override = m
	_wall.position.y = 5.0
	add_child(_wall)
	_dust = CPUParticles3D.new()
	_dust.amount = 160
	_dust.lifetime = 1.6
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(100, 4, 4)
	_dust.direction = Vector3(0, 1, 1)
	_dust.spread = 30.0
	_dust.initial_velocity_min = 6.0
	_dust.initial_velocity_max = 12.0
	_dust.gravity = Vector3(0, -2, 0)
	_dust.scale_amount_min = 3.0
	_dust.scale_amount_max = 6.0
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.albedo_color = Color(1, 1, 1, 0.5)
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = qm
	_dust.mesh = q
	_dust.position = Vector3(0, 10, 4)
	add_child(_dust)
