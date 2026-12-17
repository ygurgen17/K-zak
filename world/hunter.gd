class_name Hunter
extends Node3D
## Kaçak avcı: pistin kenarında pusuda bekler. Oyuncu yaklaşınca nişan
## alır (kırmızı ışın), sonra ateş eder. Hızlı kayana isabet ettirmesi
## zordur. Silah ya da okla yenilir; altın ve eşya düşürür.

const RANGE := 45.0
const AIM_TIME := 1.6
const COOLDOWN := 3.0
const DAMAGE := 15.0

signal died(h: Hunter)

var terrain: TerrainGen
var hp := 3
var state := "idle"
var _t := 0.0
var _laser: MeshInstance3D
var _rng := RandomNumberGenerator.new()


func setup(p_terrain: TerrainGen, at: Vector3, seed_value: int) -> void:
	terrain = p_terrain
	position = at
	_rng.seed = seed_value
	_build()


func is_dead() -> bool:
	return state == "dead"


func take_hit(dmg: int) -> void:
	if is_dead():
		return
	hp -= dmg
	state = "cooldown"
	_t = 1.2
	_laser.visible = false
	if hp <= 0:
		state = "dead"
		_t = 0.0
		died.emit(self)


func tick(delta: float, player: Player, safe: bool) -> void:
	if is_dead():
		_t += delta
		rotation.z = lerpf(rotation.z, PI * 0.5, 1.0 - exp(-6.0 * delta))
		if _t > 8.0:
			queue_free()
		return
	var pp := player.physics.pos
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	rotation.y = atan2(pp.x - position.x, pp.z - position.z)
	match state:
		"idle":
			if d < RANGE and not safe and not player.health.is_dead and not player.inside:
				state = "aim"
				_t = AIM_TIME
				EventBus.message.emit("Avcı nişan alıyor!")
				EventBus.hint.emit("hunter", "Kaçak avcı: hızlı kayarsan zor vurur. Yaklaşıp VUR ya da okla vur")
		"aim":
			_t -= delta
			_laser.visible = true
			_point_laser(pp)
			if d > RANGE * 1.2 or safe:
				state = "idle"
				_laser.visible = false
			elif _t <= 0.0:
				_fire(player)
		"cooldown":
			_t -= delta
			if _t <= 0.0:
				state = "idle"


func _fire(player: Player) -> void:
	_laser.visible = false
	state = "cooldown"
	_t = COOLDOWN
	Sfx.play_at("shot", global_position, 6.0)
	var spd := player.physics.speed() if player.mounted else 0.0
	var chance := clampf(1.1 - spd / 20.0, 0.15, 0.9)
	if _rng.randf() < chance:
		player.health.damage(DAMAGE, "hunter")
		EventBus.message.emit("Vuruldun! -%d can" % int(DAMAGE))
	else:
		EventBus.message.emit("Iskaladı!")


func _point_laser(target: Vector3) -> void:
	var from := global_position + Vector3(0, 1.4, 0)
	var to := target + Vector3(0, 1.0, 0)
	var mid := (from + to) * 0.5
	var len := from.distance_to(to)
	_laser.global_position = mid
	_laser.look_at(to, Vector3.UP)
	_laser.scale = Vector3(1, 1, len)


func _build() -> void:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = Color(0.25, 0.3, 0.2)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.12, 0.12)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.8, 0.62, 0.5)
	_box(Vector3(0.45, 0.8, 0.3), Vector3(0, 1.1, 0), coat)
	_box(Vector3(0.4, 0.75, 0.28), Vector3(0, 0.38, 0), dark)
	_box(Vector3(0.26, 0.28, 0.26), Vector3(0, 1.66, 0), skin)
	_box(Vector3(0.34, 0.12, 0.34), Vector3(0, 1.85, 0), dark)
	_box(Vector3(0.06, 0.06, 1.1), Vector3(0.18, 1.35, 0.45), dark)
	_laser = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.03, 0.03, 1.0)
	_laser.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(1, 0.1, 0.1, 0.6)
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser.material_override = lmat
	_laser.top_level = true
	_laser.visible = false
	add_child(_laser)


func _box(size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	add_child(mi)
