class_name FrozenLake
extends Node3D
## Donmuş göl: yüksek grafikte gerçek düzlem yansıma (ayna kamerası ile
## düşük çözünürlüklü yansıma dokusu), diğer ayarlarda gökyüzü yansıması.

const LAKE_SHADER := preload("res://shaders/lake.gdshader")
const LAKE_LAYER := 1 << 10

var _mat: ShaderMaterial
var _view: SubViewport
var _mirror: Camera3D
var _notifier: VisibleOnScreenNotifier3D


## Eliptik buz yüzeyi; size = çaplar (x, z).
func build(size: Vector2) -> void:
	var plane := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.5
	pm.bottom_radius = 0.5
	pm.height = 0.02
	pm.radial_segments = 48
	pm.rings = 1
	plane.mesh = pm
	plane.scale = Vector3(size.x, 1.0, size.y)
	plane.layers = LAKE_LAYER
	_mat = ShaderMaterial.new()
	_mat.shader = LAKE_SHADER
	_mat.set_shader_parameter("detail_normal", GraphicsFX.normal_tex())
	plane.material_override = _mat
	add_child(plane)
	_notifier = VisibleOnScreenNotifier3D.new()
	_notifier.aabb = AABB(Vector3(-size.x * 0.5, -1, -size.y * 0.5), Vector3(size.x, 2, size.y))
	add_child(_notifier)
	set_reflection(Profile.graphics == 2)


func set_reflection(on: bool) -> void:
	_mat.set_shader_parameter("has_reflection", 1.0 if on else 0.0)
	if on and _view == null:
		_view = SubViewport.new()
		_view.size = Vector2i(480, 270)
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_view)
		_mirror = Camera3D.new()
		_mirror.cull_mask = 0xFFFFF & ~LAKE_LAYER
		_view.add_child(_mirror)
		_mat.set_shader_parameter("reflection_tex", _view.get_texture())
	elif not on and _view:
		_view.queue_free()
		_view = null


func _process(_delta: float) -> void:
	if _view == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var want := Vector2i(480, int(480.0 * vs.y / maxf(vs.x, 1.0)))
	if _view.size != want:
		_view.size = want
	var on := _notifier.is_on_screen()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Ana kamerayı göl düzlemine göre yansıt
	var h := global_position.y
	var t := cam.global_transform
	var fwd := -t.basis.z
	var pos := Vector3(t.origin.x, 2.0 * h - t.origin.y, t.origin.z)
	_mirror.fov = cam.fov
	_mirror.near = cam.near
	_mirror.far = cam.far
	_mirror.global_position = pos
	var target := pos + Vector3(fwd.x, -fwd.y, fwd.z)
	if absf(fwd.y) < 0.99:
		_mirror.look_at(target, Vector3.UP)
