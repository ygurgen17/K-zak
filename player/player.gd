class_name Player
extends Node3D
## Oyuncu: girişleri okur, BoardPhysics'i çalıştırır, olayları
## ilgili bileşenlere iletir ve karakterin görselini günceller.

const SUBSTEPS := 2

var physics := BoardPhysics.new()
var health: HealthComponent
var terrain: TerrainGen
var world: World
## false olduğunda oyuncu girdisi alınmaz (bitiş / ölüm).
var controls_enabled := true
## Bitişten sonra otomatik yavaşlama.
var auto_brake := false

var _rider: Node3D
var _spray: CPUParticles3D
var _up := Vector3.UP
var _lean := 0.0
var _fall_tilt := 0.0


func setup(p_terrain: TerrainGen, p_world: World) -> void:
	terrain = p_terrain
	world = p_world
	var sx := terrain.center_x(0.0)
	physics.reset(Vector3(sx, terrain.height(sx, 0.0), 0.0), 0.0)
	global_position = physics.pos


func _ready() -> void:
	health = HealthComponent.new()
	health.name = "Health"
	add_child(health)
	_build_visual()


func _physics_process(delta: float) -> void:
	var steer := 0.0
	var brake := auto_brake
	var jump := false
	if controls_enabled and not health.is_dead:
		steer = Input.get_axis("steer_left", "steer_right")
		brake = brake or Input.is_action_pressed("brake")
		jump = Input.is_action_just_pressed("jump")

	var obstacles := world.obstacles_near(physics.pos.z)
	var dt := delta / SUBSTEPS
	for i in SUBSTEPS:
		var events := physics.step(dt, steer, brake, jump and i == 0, terrain, obstacles)
		for e in events:
			_handle_event(e)
	_update_visual(delta, steer)


func _handle_event(e: Dictionary) -> void:
	match e["type"]:
		"damage":
			health.damage(e["amount"], e["source"])
		"crash":
			EventBus.player_crashed.emit(e["source"])
		"trick":
			EventBus.trick_landed.emit(e["name"])
		"landed":
			EventBus.player_landed.emit(e["impact"])


func _update_visual(delta: float, steer: float) -> void:
	global_position = physics.pos
	var target_up := physics.ground_normal if physics.grounded else Vector3.UP
	_up = _up.lerp(target_up, 1.0 - exp(-10.0 * delta)).normalized()
	var fwd := physics.forward_flat()
	var z := (fwd - _up * fwd.dot(_up)).normalized()
	var x := _up.cross(z).normalized()
	global_transform.basis = Basis(x, _up, z)

	var spd := physics.speed()
	var lean_target := -steer * 0.35 * clampf(spd / 12.0, 0.2, 1.0) if physics.grounded else 0.0
	_lean = lerpf(_lean, lean_target, 1.0 - exp(-8.0 * delta))
	var fall_target := 1.35 if (physics.is_crashed() or health.is_dead) else 0.0
	_fall_tilt = lerpf(_fall_tilt, fall_target, 1.0 - exp(-9.0 * delta))
	_rider.rotation = Vector3(0.0, 0.0, _lean + _fall_tilt)

	_spray.emitting = physics.grounded and not physics.is_crashed() and (physics.braking or physics.lateral_speed > 1.5 or spd > 14.0)


func _build_visual() -> void:
	var jacket := _mat(Color(0.95, 0.42, 0.08))
	var pants := _mat(Color(0.12, 0.15, 0.28))
	var helmet := _mat(Color(0.95, 0.95, 0.97))
	var board := _mat(Color(0.8, 0.1, 0.15))
	var skin := _mat(Color(0.86, 0.68, 0.55))

	var board_mesh := BoxMesh.new()
	board_mesh.size = Vector3(0.3, 0.05, 1.55)
	_part(self, board_mesh, board, Vector3(0, 0.03, 0))

	# Binici tahtaya yan durur; yalpalama ve düşüş bu düğümle döner.
	_rider = Node3D.new()
	_rider.name = "Rider"
	add_child(_rider)
	var legs := BoxMesh.new()
	legs.size = Vector3(0.3, 0.78, 0.5)
	_part(_rider, legs, pants, Vector3(0, 0.45, 0))
	var torso := CapsuleMesh.new()
	torso.radius = 0.22
	torso.height = 0.8
	_part(_rider, torso, jacket, Vector3(0, 1.1, 0))
	var arms := BoxMesh.new()
	arms.size = Vector3(0.12, 0.12, 1.15)
	_part(_rider, arms, jacket, Vector3(0, 1.22, 0))
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.26
	_part(_rider, head, skin, Vector3(0.02, 1.6, 0))
	var hat := SphereMesh.new()
	hat.radius = 0.145
	hat.height = 0.18
	_part(_rider, hat, helmet, Vector3(0, 1.66, 0))

	_spray = CPUParticles3D.new()
	_spray.amount = 40
	_spray.lifetime = 0.6
	_spray.emitting = false
	_spray.local_coords = false
	_spray.direction = Vector3(0, 1, -0.4)
	_spray.spread = 35.0
	_spray.initial_velocity_min = 1.5
	_spray.initial_velocity_max = 3.5
	_spray.gravity = Vector3(0, -6, 0)
	_spray.scale_amount_min = 0.4
	_spray.scale_amount_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	_spray.color_ramp = fade
	var flake := QuadMesh.new()
	flake.size = Vector2(0.16, 0.16)
	var dot := Gradient.new()
	dot.set_color(0, Color(1, 1, 1, 1))
	dot.set_color(1, Color(1, 1, 1, 0))
	var dot_tex := GradientTexture2D.new()
	dot_tex.gradient = dot
	dot_tex.fill = GradientTexture2D.FILL_RADIAL
	dot_tex.fill_from = Vector2(0.5, 0.5)
	dot_tex.fill_to = Vector2(1.0, 0.5)
	dot_tex.width = 32
	dot_tex.height = 32
	var flake_mat := StandardMaterial3D.new()
	flake_mat.albedo_texture = dot_tex
	flake_mat.vertex_color_use_as_albedo = true
	flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flake.material = flake_mat
	_spray.mesh = flake
	_spray.position = Vector3(0, 0.05, -0.6)
	add_child(_spray)


static func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	return m
