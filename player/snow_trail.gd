class_name SnowTrail
extends MeshInstance3D
## Karda iz: tahtanın / kızağın arkasında kalan şerit.

const MAX_POINTS := 160
const MIN_STEP := 0.6
const HALF_WIDTH := 0.16

var player: Player
var _points: Array[Vector3] = []
var _sides: Array[Vector3] = []
var _imesh := ImmediateMesh.new()


func _ready() -> void:
	mesh = _imesh
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.78, 0.9, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = m


func _process(_delta: float) -> void:
	if player == null:
		return
	var ph := player.physics
	var on_snow := player.mounted and ph.grounded and not ph.is_crashed()
	if on_snow:
		var p := ph.pos + Vector3(0, 0.04, 0)
		if _points.is_empty() or _points[-1].distance_to(p) > MIN_STEP:
			_points.append(p)
			var side := ph.forward_flat().cross(Vector3.UP).normalized()
			var w := HALF_WIDTH * (2.2 if Profile.riding_sled() else 1.0)
			_sides.append(side * w)
			if _points.size() > MAX_POINTS:
				_points.pop_front()
				_sides.pop_front()
	elif not _points.is_empty() and not ph.grounded:
		# Havada iz kopar: yeni şerit başlat
		_points.append(Vector3.INF)
		_sides.append(Vector3.ZERO)
	_rebuild()


func _rebuild() -> void:
	_imesh.clear_surfaces()
	var any := false
	for i in _points.size() - 1:
		if _points[i] != Vector3.INF and _points[i + 1] != Vector3.INF:
			any = true
			break
	if not any:
		return
	_imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _points.size() - 1:
		var a := _points[i]
		var b := _points[i + 1]
		if a == Vector3.INF or b == Vector3.INF:
			continue
		var sa := _sides[i]
		var sb := _sides[i + 1]
		_imesh.surface_add_vertex(a - sa)
		_imesh.surface_add_vertex(a + sa)
		_imesh.surface_add_vertex(b + sb)
		_imesh.surface_add_vertex(a - sa)
		_imesh.surface_add_vertex(b + sb)
		_imesh.surface_add_vertex(b - sb)
	_imesh.surface_end()
