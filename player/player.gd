class_name Player
extends Node3D
## Oyuncu: girişleri okur, BoardPhysics'i çalıştırır, hayatta kalma
## bileşenlerini (can, enerji, envanter) yönetir, tahtadan inip binmeyi,
## eşya kullanmayı ve ateş yakmayı sağlar, karakterin pozunu günceller.

signal mounted_changed(mounted: bool)

const SUBSTEPS := 2
const DISMOUNT_MAX_SPEED := 2.0
const TREE_RANGE := 5.0
const DIG_TIME := 4.0
const CHOP_TIME := 2.5
const DIG_ENERGY := 4.0
const CHOP_ENERGY := 3.0

# Enerji tüketimi
const ENERGY_PER_METER := 1.0 / 28.0
const ENERGY_GAS_PER_SEC := 1.6
const ENERGY_JUMP := 1.5
const ENERGY_REST_PER_SEC := 1.0
const EXHAUSTION_DAMAGE_PER_SEC := 0.6

var physics := BoardPhysics.new()
var health: HealthComponent
var energy: EnergyComponent
var inventory: Inventory
var terrain: TerrainGen
var world: World
## false olduğunda oyuncu girdisi alınmaz (bitiş / ölüm).
var controls_enabled := true
## Bitişten sonra otomatik yavaşlama.
var auto_brake := false
## Tahtanın üstünde mi (false = mola veriyor).
var mounted := true
## Süren iş: "" / "dig" / "chop"
var action := ""
var action_left := 0.0
var action_total := 0.0
## Güç geliştirmesine bağlı iş hızı çarpanı.
var work_speed := 1.0

var _rider: Node3D
var _board: MeshInstance3D
var _sled: Node3D
var _tool: Node3D
var _shovel_mesh: Node3D
var _axe_mesh: Node3D
var _wind: AudioStreamPlayer
var _slide: AudioStreamPlayer
var _work_sound_t := 0.0
var _arms: MeshInstance3D
var _spray: CPUParticles3D
var _up := Vector3.UP
var _lean := 0.0
var _pitch := 0.0
var _crouch := 0.0
var _fall_tilt := 0.0
var _steer := 0.0
var _last_pos := Vector3.ZERO


func setup(p_terrain: TerrainGen, p_world: World) -> void:
	terrain = p_terrain
	world = p_world
	var sx := terrain.center_x(0.0)
	physics.reset(Vector3(sx, terrain.height(sx, 0.0), 0.0), 0.0)
	global_position = physics.pos
	_last_pos = physics.pos


func _ready() -> void:
	health = HealthComponent.new()
	health.name = "Health"
	add_child(health)
	energy = EnergyComponent.new()
	energy.name = "Energy"
	add_child(energy)
	inventory = Inventory.new()
	inventory.name = "Inventory"
	add_child(inventory)
	# Çanta profille aynı sözlüğü paylaşır: her değişiklik kaydedilir.
	inventory.counts = Profile.inventory
	inventory.changed.connect(Profile.mark_changed)
	_build_visual()
	apply_loadout()
	energy.current = energy.max_energy
	Profile.changed.connect(apply_loadout)
	_wind = Sfx.make_loop("wind", self)
	_wind.volume_db = -18.0
	_wind.play()
	_slide = Sfx.make_loop("slide", self)
	_slide.volume_db = -40.0
	_slide.play()


## Ekipman ve geliştirmeleri fiziğe ve görsele uygular.
func apply_loadout() -> void:
	var e := Profile.upgrade_level("energy")
	energy.max_energy = 100.0 + 25.0 * e
	energy.current = minf(energy.current, energy.max_energy)
	energy.changed.emit(energy.current, energy.max_energy)
	var p := Profile.upgrade_level("power")
	physics.gas_accel = 4.0 * (1.0 + 0.25 * p)
	work_speed = 1.0 + 0.2 * p
	if Profile.ride == "sled":
		var u := Profile.upgrade_level("sled")
		physics.friction = 0.075 * (1.0 - 0.1 * u)
		physics.drag = 0.0068 * (1.0 - 0.07 * u)
		physics.edge_grip = 6.5 * (1.0 + 0.1 * u)
		physics.turn_mult = 0.8 * (1.0 + 0.08 * u)
		physics.misalign_limit = 99.0  # Kızak yan inişte devrilmez
		physics.jump_speed = 4.2
		physics.brake_decel = 9.0
	else:
		var u := Profile.upgrade_level("snowboard")
		physics.friction = 0.06 * (1.0 - 0.1 * u)
		physics.drag = 0.0055
		physics.edge_grip = 8.0 * (1.0 + 0.1 * u)
		physics.turn_mult = 1.0 + 0.08 * u
		physics.misalign_limit = 1.0
		physics.jump_speed = 5.2
		physics.brake_decel = 7.0
	if _board:
		_board.visible = Profile.ride != "sled"
		_sled.visible = Profile.ride == "sled"


# ---------------------------------------------------------------- Eylemler

func can_dismount() -> bool:
	return mounted and controls_enabled and physics.grounded and not physics.is_crashed() \
		and physics.speed() < DISMOUNT_MAX_SPEED and not health.is_dead


func toggle_mount() -> void:
	if mounted:
		if not can_dismount():
			EventBus.message.emit("Önce dur (fren)")
			return
		mounted = false
		physics.vel = Vector3.ZERO
		EventBus.message.emit("Mola verdin")
	else:
		mounted = true
		action = ""
		physics.heading = _downhill_heading()
	mounted_changed.emit(mounted)


## Kürekle kar kaz: çukur dinlenmeyi artırır ve ateş için gereklidir.
func start_dig() -> void:
	if mounted:
		EventBus.message.emit("Kazmak için önce dur ve in")
	elif action != "":
		return
	elif SnowPit.nearest_in_range(get_tree(), physics.pos) != null:
		EventBus.message.emit("Burada zaten çukur var")
	else:
		_begin("dig", DIG_TIME / (1.0 + 0.4 * Profile.upgrade_level("shovel")) / work_speed)


## Baltayla yakındaki ağaçtan odun kes.
func start_chop() -> void:
	if mounted:
		EventBus.message.emit("Odun kesmek için önce dur ve in")
	elif action != "":
		return
	elif not Profile.owned.get("axe", false):
		EventBus.message.emit("Balta yok: marketten al")
	elif world.nearest_tree_distance(physics.pos) > TREE_RANGE:
		EventBus.message.emit("Bir ağaca yaklaş")
	else:
		_begin("chop", CHOP_TIME / work_speed)


func _begin(kind: String, duration: float) -> void:
	action = kind
	action_total = duration
	action_left = duration
	_work_sound_t = 0.0


func action_ratio() -> float:
	return 1.0 - action_left / action_total if action != "" else 0.0


func _finish_action() -> void:
	var kind := action
	action = ""
	if kind == "dig":
		energy.drain(DIG_ENERGY)
		var pit := SnowPit.new()
		get_parent().add_child(pit)
		pit.global_position = Vector3(physics.pos.x, terrain.height(physics.pos.x, physics.pos.z), physics.pos.z)
		EventBus.message.emit("Çukur hazır: daha iyi dinlenirsin, ateş yakabilirsin")
	elif kind == "chop":
		energy.drain(CHOP_ENERGY)
		var amount := 1 + Profile.upgrade_level("axe")
		inventory.add(ItemDB.WOOD, amount)
		EventBus.message.emit("+%d Odun" % amount)


## Dinlenme düzeyi: ateş (hızlı) > çukur (orta) > açıkta (az).
func rest_state() -> String:
	if mounted:
		return ""
	if Campfire.nearest_in_range(get_tree(), physics.pos) != null:
		return "fire"
	if SnowPit.nearest_in_range(get_tree(), physics.pos) != null:
		return "pit"
	return "open"


## Envanterdeki bir eşyayı kullanır. Sonucu mesaj olarak bildirir.
func use_item(id: String) -> void:
	if health.is_dead:
		return
	if id == ItemDB.LIGHTER or id == ItemDB.WOOD:
		try_light_fire()
		return
	if not inventory.has(id):
		EventBus.message.emit("%s yok" % ItemDB.display_name(id))
		return
	var data: Dictionary = ItemDB.ITEMS[id]
	if id == ItemDB.MEDKIT and health.current >= health.max_health:
		EventBus.message.emit("Canın zaten dolu")
		return
	if id == ItemDB.FOOD and energy.current >= energy.max_energy and health.current >= health.max_health:
		EventBus.message.emit("Tokluk: şimdi gerek yok")
		return
	inventory.take(id)
	Sfx.play("eat" if id == ItemDB.FOOD else "pickup", -3.0)
	energy.restore(data["energy"])
	health.heal(data["health"])
	var parts: Array[String] = []
	if data["health"] > 0.0:
		parts.append("+%d can" % int(data["health"]))
	if data["energy"] > 0.0:
		parts.append("+%d enerji" % int(data["energy"]))
	EventBus.message.emit("%s: %s" % [ItemDB.display_name(id), ", ".join(parts)])


func try_light_fire() -> void:
	if mounted:
		EventBus.message.emit("Ateş için önce dur ve tahtadan in")
		return
	var pit := SnowPit.nearest_in_range(get_tree(), physics.pos)
	if pit == null:
		EventBus.message.emit("Önce kar kaz: çukursuz ateş yanmaz")
		return
	if Campfire.nearest_in_range(get_tree(), physics.pos) != null:
		EventBus.message.emit("Ateş zaten yanıyor")
		return
	if not inventory.has(ItemDB.LIGHTER):
		EventBus.message.emit("Çakmağın yok")
		return
	if not inventory.has(ItemDB.WOOD):
		EventBus.message.emit("Odun yok: baltayla kes ya da marketten al")
		return
	inventory.take(ItemDB.LIGHTER)
	inventory.take(ItemDB.WOOD)
	var fire := Campfire.new()
	get_parent().add_child(fire)
	fire.global_position = pit.global_position
	pit.has_fire = true
	EventBus.fire_lit.emit(fire.global_position)
	EventBus.message.emit("Ateş yandı: hızlı dinlenme")


# ---------------------------------------------------------------- Döngü

func _physics_process(delta: float) -> void:
	var active := controls_enabled and not health.is_dead
	_update_sound(delta)
	if not mounted:
		_rest(delta)
		_update_visual(delta, 0.0)
		return

	var steer_in := 0.0
	var brake := auto_brake
	var jump := false
	var gas := false
	if active:
		steer_in = Input.get_axis("steer_left", "steer_right")
		# Hassasiyet eğrisi: küçük hareketler yumuşak, tam basış keskin.
		steer_in = signf(steer_in) * pow(absf(steer_in), 1.5)
		brake = brake or Input.is_action_pressed("brake")
		jump = Input.is_action_just_pressed("jump")
		if jump and physics.grounded and not physics.is_crashed():
			Sfx.play("jump", -6.0)
		gas = Input.is_action_pressed("accelerate")
	_steer = move_toward(_steer, steer_in, delta * 5.0)

	physics.gas = gas
	physics.fatigue = 1.0 if energy.is_empty() else 0.0
	var obstacles := world.obstacles_near(physics.pos.z)
	var dt := delta / SUBSTEPS
	var was_grounded := physics.grounded
	for i in SUBSTEPS:
		var events := physics.step(dt, _steer, brake, jump and i == 0, terrain, obstacles)
		for e in events:
			_handle_event(e)
	_spend_energy(delta, jump and was_grounded)
	_update_visual(delta, _steer)


func _spend_energy(delta: float, jumped: bool) -> void:
	var moved := Vector2(physics.pos.x - _last_pos.x, physics.pos.z - _last_pos.z).length()
	_last_pos = physics.pos
	if health.is_dead:
		return
	var cost := moved * ENERGY_PER_METER
	if physics.gassing:
		cost += ENERGY_GAS_PER_SEC * delta
	if jumped:
		cost += ENERGY_JUMP
	energy.drain(cost)
	if energy.is_empty():
		health.damage(EXHAUSTION_DAMAGE_PER_SEC * delta, "exhaustion")


func _rest(delta: float) -> void:
	physics.vel = Vector3.ZERO
	_last_pos = physics.pos
	if action != "":
		action_left -= delta
		_work_sound_t -= delta
		if _work_sound_t <= 0.0:
			_work_sound_t = 0.6
			Sfx.play("dig" if action == "dig" else "chop", -4.0)
		if action_left <= 0.0:
			_finish_action()
		return
	match rest_state():
		"fire":
			health.heal(Campfire.HEAL_PER_SEC * delta)
			energy.restore(Campfire.ENERGY_PER_SEC * delta)
		"pit":
			health.heal(SnowPit.HEAL_PER_SEC * delta)
			energy.restore(SnowPit.ENERGY_PER_SEC * delta)
		_:
			energy.restore(ENERGY_REST_PER_SEC * delta)


func _update_sound(delta: float) -> void:
	var spd := physics.speed() if mounted else 0.0
	var k := 1.0 - exp(-6.0 * delta)
	_wind.volume_db = lerpf(_wind.volume_db, clampf(-20.0 + spd * 0.5, -20.0, -6.0), k)
	var sliding := mounted and physics.grounded and not physics.is_crashed() and spd > 2.0
	var target := clampf(-22.0 + spd * 0.6 + (6.0 if physics.braking else 0.0), -22.0, -3.0) if sliding else -60.0
	_slide.volume_db = lerpf(_slide.volume_db, target, k)
	_slide.pitch_scale = clampf(0.8 + spd / 40.0, 0.8, 1.5)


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


func _downhill_heading() -> float:
	var n := terrain.normal(physics.pos.x, physics.pos.z)
	return atan2(n.x, n.z) if Vector2(n.x, n.z).length() > 0.01 else 0.0


# ---------------------------------------------------------------- Görsel

func _update_visual(delta: float, steer: float) -> void:
	global_position = physics.pos
	var target_up := physics.ground_normal if (physics.grounded and mounted) else Vector3.UP
	_up = _up.lerp(target_up, 1.0 - exp(-10.0 * delta)).normalized()
	var fwd := physics.forward_flat()
	var z := (fwd - _up * fwd.dot(_up)).normalized()
	var x := _up.cross(z).normalized()
	global_transform.basis = Basis(x, _up, z)

	var k := 1.0 - exp(-8.0 * delta)
	var spd := physics.speed()
	var down := physics.is_crashed() or health.is_dead
	# Hızlanırken öne eğilip çömelir, frende geriye yaslanır, dönüşte yana yatar.
	var lean_t := -steer * 0.35 * clampf(spd / 12.0, 0.2, 1.0) if physics.grounded and mounted else 0.0
	var pitch_t := 0.0
	var crouch_t := 0.0
	if mounted and not down:
		if physics.gassing:
			pitch_t = 0.35
			crouch_t = 0.22
		elif physics.braking:
			pitch_t = -0.35
			crouch_t = 0.1
		elif not physics.grounded:
			crouch_t = 0.25
		else:
			crouch_t = clampf(spd / 30.0, 0.0, 0.15)
	_lean = lerpf(_lean, lean_t, k)
	_pitch = lerpf(_pitch, pitch_t, k)
	_crouch = lerpf(_crouch, crouch_t, k)
	_fall_tilt = lerpf(_fall_tilt, 1.35 if down else 0.0, 1.0 - exp(-9.0 * delta))

	var sled := Profile.ride == "sled"
	if mounted and sled:
		# Kızakta oturur, yüzü ileri bakar.
		_rider.position = Vector3(0, -0.42 - _crouch * 0.3, -0.1)
		_rider.rotation = Vector3(-_lean * 0.8 + _fall_tilt, -PI * 0.5, -_pitch * 0.4)
		_sled.position = Vector3.ZERO
		_sled.rotation = Vector3.ZERO
	elif mounted:
		_rider.position = Vector3(0, -_crouch, 0)
		_rider.rotation = Vector3(_pitch, 0.0, _lean + _fall_tilt)
		_board.position = Vector3(0, 0.03, 0)
		_board.rotation = Vector3.ZERO
	else:
		# İnmiş: tahta / kızak yanda, karakter ayakta.
		_rider.position = Vector3.ZERO
		_rider.rotation = Vector3(0, PI * 0.5, _fall_tilt)
		_board.position = Vector3(0.9, 0.35, 0.2)
		_board.rotation = Vector3(0, 0, 1.2)
		_sled.position = Vector3(1.3, 0, 0)
		_sled.rotation = Vector3(0, 0.4, 0)
	_tool.visible = action != ""
	_shovel_mesh.visible = action == "dig"
	_axe_mesh.visible = action == "chop"
	if action != "":
		var swing := sin(Time.get_ticks_msec() * 0.009) * 0.7
		_arms.rotation.x = PI * 0.5 + swing
		_tool.rotation.x = swing
	elif not mounted:
		_arms.rotation.x = PI * 0.5  # Ayaktayken kollar aşağıda
	else:
		_arms.rotation.x = -0.6 if physics.braking else 0.0

	_spray.emitting = mounted and physics.grounded and not physics.is_crashed() \
		and (physics.braking or physics.lateral_speed > 1.5 or spd > 14.0)


func _build_visual() -> void:
	var jacket := _mat(Color(0.95, 0.42, 0.08))
	var pants := _mat(Color(0.12, 0.15, 0.28))
	var helmet := _mat(Color(0.95, 0.95, 0.97))
	var board := _mat(Color(0.8, 0.1, 0.15))
	var skin := _mat(Color(0.86, 0.68, 0.55))

	var board_mesh := BoxMesh.new()
	board_mesh.size = Vector3(0.3, 0.05, 1.55)
	_board = _part(self, board_mesh, board, Vector3(0, 0.03, 0))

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
	_arms = _part(_rider, arms, jacket, Vector3(0, 1.22, 0))
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.26
	_part(_rider, head, skin, Vector3(0.02, 1.6, 0))
	var hat := SphereMesh.new()
	hat.radius = 0.145
	hat.height = 0.18
	_part(_rider, hat, helmet, Vector3(0, 1.66, 0))

	# Kızak: iki kızak demiri, oturak ve kıvrık ön.
	var wood := _mat(Color(0.55, 0.33, 0.16))
	var metal := _mat(Color(0.25, 0.25, 0.28))
	_sled = Node3D.new()
	add_child(_sled)
	for side in [-0.3, 0.3]:
		var run := BoxMesh.new()
		run.size = Vector3(0.06, 0.06, 1.7)
		_part(_sled, run, metal, Vector3(side, 0.03, 0))
		var post := BoxMesh.new()
		post.size = Vector3(0.06, 0.18, 0.06)
		_part(_sled, post, wood, Vector3(side, 0.12, 0.5))
		_part(_sled, post, wood, Vector3(side, 0.12, -0.5))
	var seat := BoxMesh.new()
	seat.size = Vector3(0.72, 0.06, 1.3)
	_part(_sled, seat, wood, Vector3(0, 0.22, 0))
	var nose := BoxMesh.new()
	nose.size = Vector3(0.66, 0.06, 0.35)
	var nm := _part(_sled, nose, wood, Vector3(0, 0.3, 0.8))
	nm.rotation.x = -0.7
	_sled.visible = false

	# Elde tutulan alet (kürek / balta)
	_tool = Node3D.new()
	_tool.position = Vector3(0, 1.0, 0.45)
	_rider.add_child(_tool)
	var handle := CylinderMesh.new()
	handle.top_radius = 0.025
	handle.bottom_radius = 0.025
	handle.height = 0.9
	_shovel_mesh = Node3D.new()
	_tool.add_child(_shovel_mesh)
	_part(_shovel_mesh, handle, wood, Vector3(0, -0.2, 0))
	var blade := BoxMesh.new()
	blade.size = Vector3(0.22, 0.28, 0.03)
	_part(_shovel_mesh, blade, metal, Vector3(0, -0.75, 0))
	_axe_mesh = Node3D.new()
	_tool.add_child(_axe_mesh)
	_part(_axe_mesh, handle, wood, Vector3(0, -0.2, 0))
	var head_b := BoxMesh.new()
	head_b.size = Vector3(0.05, 0.14, 0.24)
	_part(_axe_mesh, head_b, metal, Vector3(0, -0.6, 0.08))
	_tool.visible = false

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
