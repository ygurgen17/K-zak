class_name CabinInterior
extends Node3D
## Kulübenin içi: şömine, yatak, ocak, tezgâh ve satıcı, sandık,
## harita panosu, yaşlı dağcı, tamir tezgâhı. Dünyanın çok üstünde
## ayrı bir odada kurulur; girince kamera buraya geçer.

const ORIGIN := Vector3(0, 4000, 0)

var camera: Camera3D
var _fire_light: OmniLight3D


func _ready() -> void:
	position = ORIGIN
	var wood := ModelKit.pbr("wood", Color(0.45, 0.29, 0.16))
	var dark := ModelKit.pbr("wood", Color(0.28, 0.18, 0.1))
	var stone := ModelKit.pbr("rock", Color(0.42, 0.41, 0.43))
	var cloth := ModelKit.pbr("fabric", Color(0.65, 0.18, 0.15))
	var white := ModelKit.pbr("fabric", Color(0.9, 0.9, 0.88))
	var metal := ModelKit.pbr("metal", Color(0.3, 0.3, 0.33))
	var green := ModelKit.pbr("fabric", Color(0.2, 0.35, 0.25))
	var skin := Color(0.82, 0.64, 0.5)

	# Oda: 8 x 3.2 x 7
	_box(Vector3(8, 0.2, 7), Vector3(0, -0.1, 0), dark)
	_box(Vector3(8, 0.2, 7), Vector3(0, 3.3, 0), dark)
	_box(Vector3(8, 3.2, 0.2), Vector3(0, 1.6, -3.5), wood)
	_box(Vector3(0.2, 3.2, 7), Vector3(-4, 1.6, 0), wood)
	_box(Vector3(0.2, 3.2, 7), Vector3(4, 1.6, 0), wood)
	for i in 6:
		_box(Vector3(8, 0.08, 0.1), Vector3(0, 0.4 + i * 0.5, -3.38), dark)
	# Halı
	_box(Vector3(3, 0.03, 2), Vector3(0, 0.02, -0.5), cloth)

	# Şömine (arka duvar ortası)
	_box(Vector3(2.2, 2.4, 0.8), Vector3(0, 1.2, -3.1), stone)
	_box(Vector3(1.2, 1.0, 0.5), Vector3(0, 0.6, -2.75), ModelKit.pbr("rock", Color(0.08, 0.06, 0.05)))
	_box(Vector3(0.6, 1.0, 0.6), Vector3(0, 2.8, -3.1), stone)
	var flame := CPUParticles3D.new()
	flame.amount = 30
	flame.lifetime = 0.7
	flame.direction = Vector3.UP
	flame.spread = 15.0
	flame.initial_velocity_min = 0.6
	flame.initial_velocity_max = 1.2
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flame.emission_box_extents = Vector3(0.35, 0.05, 0.1)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.3))
	ramp.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	flame.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(0.25, 0.25)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	q.material = fm
	flame.mesh = q
	flame.position = Vector3(0, 0.2, -2.7)
	add_child(flame)
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.6, 0.3)
	_fire_light.light_energy = 2.5
	_fire_light.omni_range = 9.0
	_fire_light.position = Vector3(0, 0.9, -2.2)
	add_child(_fire_light)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.85, 0.6)
	lamp.light_energy = 1.6
	lamp.omni_range = 10.0
	lamp.position = Vector3(0, 2.8, 1.0)
	add_child(lamp)

	# Yatak (sol)
	_box(Vector3(1.4, 0.45, 2.3), Vector3(-3.1, 0.25, -1.9), wood)
	_box(Vector3(1.3, 0.15, 2.2), Vector3(-3.1, 0.55, -1.9), white)
	_box(Vector3(1.3, 0.12, 1.4), Vector3(-3.1, 0.66, -1.5), cloth)
	# Ocak ve masa (sağ arka)
	_box(Vector3(1.0, 0.9, 0.8), Vector3(3.3, 0.45, -2.9), metal)
	_box(Vector3(0.3, 0.3, 0.3), Vector3(3.3, 1.05, -2.9), dark)
	_box(Vector3(1.4, 0.08, 0.9), Vector3(2.0, 0.85, -1.2), wood)
	for x in [1.4, 2.6]:
		_box(Vector3(0.08, 0.85, 0.08), Vector3(x, 0.42, -1.2), dark)
	# Tezgâh ve satıcı (sağ ön)
	_box(Vector3(0.8, 1.1, 2.2), Vector3(3.3, 0.55, 1.2), wood)
	_person(Vector3(3.6, 0, 2.2), Color(0.25, 0.4, 0.6), skin, PI * 0.5)
	# Sandık (sol ön)
	_box(Vector3(1.1, 0.6, 0.7), Vector3(-3.2, 0.3, 1.4), dark)
	_box(Vector3(1.15, 0.1, 0.75), Vector3(-3.2, 0.62, 1.4), metal)
	# Harita panosu (sol duvar)
	_box(Vector3(0.05, 1.0, 1.4), Vector3(-3.9, 1.8, 0.0), ModelKit.pbr("fabric", Color(0.85, 0.78, 0.6)))
	_box(Vector3(0.06, 0.3, 0.06), Vector3(-3.88, 1.9, 0.2), cloth)
	# Tamir tezgâhı (sağ duvar ortası)
	_box(Vector3(0.8, 0.9, 1.2), Vector3(3.5, 0.45, -0.6 + 1.0), green)
	# Yaşlı dağcı (şömine yanında oturan)
	_box(Vector3(0.6, 0.45, 0.6), Vector3(-1.6, 0.22, -2.2), wood)
	_person(Vector3(-1.6, 0.25, -2.2), Color(0.45, 0.35, 0.2), skin, 0.6, true)

	camera = Camera3D.new()
	camera.fov = 62.0
	camera.position = Vector3(0.4, 2.0, 3.3)
	add_child(camera)
	camera.look_at(global_position + Vector3(0.2, 0.9, -1.2), Vector3.UP)


func _process(_delta: float) -> void:
	_fire_light.light_energy = 2.3 + sin(Time.get_ticks_msec() * 0.02) * 0.2 + randf() * 0.15


## Kulübedeki kişiler (satıcı, yaşlı dağcı): aynı insan modeli.
func _person(at: Vector3, coat: Color, skin: Color, yaw: float, beard := false) -> void:
	var p := Humanoid.new()
	p.position = at
	p.rotation.y = yaw
	add_child(p)
	p.build({"jacket": coat, "skin": skin, "pants": Color(0.2, 0.2, 0.25), "hat": Color(0.5, 0.15, 0.12)})
	if beard:
		ModelKit.part(p.head, ModelKit.ellipsoid(Vector3(0.08, 0.07, 0.05)), ModelKit.pbr("fur", Color(0.85, 0.85, 0.85)), Vector3(0, 0.02, 0.08))


func _box(size: Vector3, at: Vector3, mat: Material) -> void:
	ModelKit.part(self, ModelKit.box(size), mat, at)


func _mi(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> void:
	ModelKit.part(parent, mesh, mat, at)
