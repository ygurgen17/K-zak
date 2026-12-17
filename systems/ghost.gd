class_name Ghost
extends Node3D
## Hayalet yarış: koşuyu kaydeder; bölümün en iyi koşusunu şeffaf bir
## binici olarak oynatır. En iyi süre geçilince yeni kayıt saklanır.

const STEP := 0.1

var player: Player
var level_key := ""
var best_time := INF

var _rec := PackedFloat32Array()   # t, x, y, z, heading
var _play := PackedFloat32Array()
var _rec_t := 0.0
var _t := 0.0
var _body: Node3D


func setup(p_player: Player, key: String) -> void:
	player = p_player
	level_key = key
	_load()
	_build()
	visible = _play.size() > 0


func _path() -> String:
	return "user://ghost_%s.dat" % level_key


func _load() -> void:
	if not FileAccess.file_exists(_path()):
		return
	var f := FileAccess.open(_path(), FileAccess.READ)
	if f == null:
		return
	best_time = f.get_float()
	_play = f.get_var()
	f.close()


func _physics_process(delta: float) -> void:
	if player == null or not player.controls_enabled:
		return
	_t += delta
	_rec_t -= delta
	if _rec_t <= 0.0:
		_rec_t = STEP
		var p := player.physics.pos
		_rec.append_array(PackedFloat32Array([_t, p.x, p.y, p.z, player.physics.heading]))
	_update_ghost()


func _update_ghost() -> void:
	var n := _play.size() / 5
	if n < 2:
		return
	var i := clampi(int(_t / STEP), 0, n - 2)
	var a := i * 5
	var b := a + 5
	var k := clampf((_t - _play[a]) / maxf(0.001, _play[b] - _play[a]), 0.0, 1.0)
	position = Vector3(_play[a + 1], _play[a + 2], _play[a + 3]).lerp(Vector3(_play[b + 1], _play[b + 2], _play[b + 3]), k)
	rotation.y = lerp_angle(_play[a + 4], _play[b + 4], k)
	visible = _t < _play[(n - 1) * 5] + 1.0


## Bitişte çağrılır: daha iyiyse kaydı saklar. Yeni rekor mu?
func finish(time_s: float) -> bool:
	if time_s >= best_time or OS.get_cmdline_user_args().has("--scenario"):
		return false
	best_time = time_s
	var f := FileAccess.open(_path(), FileAccess.WRITE)
	if f:
		f.store_float(time_s)
		f.store_var(_rec)
		f.close()
	return true


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.85, 1.0, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for part: Array in [[Vector3(0.3, 0.05, 1.5), Vector3(0, 0.03, 0)], [Vector3(0.3, 0.78, 0.5), Vector3(0, 0.45, 0)],
			[Vector3(0.4, 0.75, 0.35), Vector3(0, 1.1, 0)], [Vector3(0.26, 0.26, 0.26), Vector3(0, 1.6, 0)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		mi.mesh = bm
		mi.material_override = m
		mi.position = part[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(mi)
