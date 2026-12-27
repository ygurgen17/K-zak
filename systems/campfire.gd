class_name Campfire
extends Node3D
## Kamp ateşi: kar çukurunda, odun ve çakmakla yakılır. Belli süre yanar;
## yakınında dinlenen karakterin canını ve enerjisini hızla yeniler.
## Vahşi hayvanlar ateşten korkar.

const DURATION := 60.0
const RANGE := 5.0
const HEAL_PER_SEC := 3.0
const ENERGY_PER_SEC := 7.0

var time_left := DURATION
var _light: OmniLight3D
var _flame: CPUParticles3D
var _sound: AudioStreamPlayer3D


static func nearest_in_range(tree: SceneTree, at: Vector3) -> Campfire:
	for n in tree.get_nodes_in_group("campfire"):
		var f := n as Campfire
		if f and f.time_left > 0.0 and f.global_position.distance_to(at) <= RANGE:
			return f
	return null


func _ready() -> void:
	add_to_group("campfire")
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.2, 0.12)
	for i in 3:
		var log_mesh := CylinderMesh.new()
		log_mesh.top_radius = 0.09
		log_mesh.bottom_radius = 0.09
		log_mesh.height = 0.9
		log_mesh.radial_segments = 6
		var mi := MeshInstance3D.new()
		mi.mesh = log_mesh
		mi.material_override = wood
		mi.rotation = Vector3(PI * 0.5, i * TAU / 3.0, 0.0)
		mi.position.y = 0.1
		add_child(mi)

	var embers := GraphicsFX.particles(14, 2.2, PackedColorArray([Color(1.0, 0.7, 0.2, 1.0), Color(1.0, 0.3, 0.05, 0.0)]), 0.06, true)
	embers.direction = Vector3.UP
	embers.spread = 25.0
	embers.initial_velocity_min = 1.0
	embers.initial_velocity_max = 2.4
	embers.gravity = Vector3(0.3, 0.4, 0)
	embers.local_coords = true
	embers.position.y = 0.4
	add_child(embers)
	_flame = CPUParticles3D.new()
	_flame.amount = 36
	_flame.lifetime = 0.8
	_flame.direction = Vector3.UP
	_flame.spread = 12.0
	_flame.initial_velocity_min = 0.8
	_flame.initial_velocity_max = 1.6
	_flame.gravity = Vector3(0, 0.6, 0)
	_flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_flame.emission_sphere_radius = 0.2
	_flame.scale_amount_min = 0.6
	_flame.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.3, 1.0))
	ramp.add_point(0.4, Color(1.0, 0.4, 0.05, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.3, 0.1, 0.05, 0.0))
	_flame.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var dot := Gradient.new()
	dot.set_color(0, Color(1, 1, 1, 1))
	dot.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = dot
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	fm.albedo_texture = tex
	q.material = fm
	_flame.mesh = q
	_flame.position.y = 0.2
	add_child(_flame)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.25)
	_light.omni_range = 9.0
	_light.light_energy = 2.0
	_light.position.y = 0.8
	add_child(_light)

	_sound = Sfx.make_loop("fire", self, true)
	_sound.volume_db = -4.0
	_sound.play()


func _process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		_flame.emitting = false
		_sound.volume_db = move_toward(_sound.volume_db, -60.0, delta * 30.0)
		_light.light_energy = move_toward(_light.light_energy, 0.0, delta * 2.0)
		if _light.light_energy <= 0.0 and time_left < -2.0:
			queue_free()
		return
	var fade := clampf(time_left / 8.0, 0.2, 1.0)
	_light.light_energy = (1.8 + sin(Time.get_ticks_msec() * 0.023) * 0.25 + randf() * 0.2) * fade
