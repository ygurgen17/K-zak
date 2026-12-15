extends Node3D
## Oyunun giriş noktası: dünyayı kurar, oyuncu/kamera/arayüzü bağlar
## ve koşu durumunu (oynanıyor / bitti / öldü) yönetir.

enum State { LOADING, PLAYING, ENDED }

const WORLD_SEED := 1337

var state := State.LOADING
var run_time := 0.0

var terrain: TerrainGen
var world: World
var player: Player
var camera: FollowCamera
var hud: Hud
var pickups: Pickups


func _ready() -> void:
	terrain = TerrainGen.new(WORLD_SEED)
	_setup_environment()

	hud = Hud.new()
	hud.restart_requested.connect(_restart)
	add_child(hud)

	camera = FollowCamera.new()
	camera.terrain = terrain
	add_child(camera)
	camera.current = true

	world = World.new()
	world.name = "World"
	world.terrain = terrain
	add_child(world)
	await world.generate_all(hud.set_loading)

	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.setup(terrain, world)
	player.health.died.connect(_on_died)

	pickups = Pickups.new()
	pickups.name = "Pickups"
	add_child(pickups)
	pickups.setup(terrain, world, player)

	camera.target = player
	camera.snap()
	hud.bind(player, terrain)
	hud.hide_loading()
	state = State.PLAYING
	if "--autoplay" in OS.get_cmdline_user_args():
		add_child(load("res://tests/autoplay.gd").new())
	if "--scenario" in OS.get_cmdline_user_args():
		add_child(load("res://tests/scenario.gd").new())


func _physics_process(delta: float) -> void:
	if state != State.PLAYING:
		return
	run_time += delta
	hud.set_time(run_time)
	if player.physics.pos.z >= TerrainGen.LENGTH:
		_on_finished()


func _on_finished() -> void:
	state = State.ENDED
	player.controls_enabled = false
	player.auto_brake = true
	EventBus.run_finished.emit(run_time)
	var t := int(run_time)
	hud.show_end("Dağın eteğine ulaştın!", "Süre %02d:%02d   ·   Can %d" % [t / 60, t % 60, int(ceil(player.health.current))])


func _on_died() -> void:
	if state == State.ENDED:
		return
	state = State.ENDED
	player.controls_enabled = false
	var done := player.physics.pos.z / TerrainGen.LENGTH * 100.0
	hud.show_end("Bayıldın", "Yolun %%%d kadarını indin." % int(clampf(done, 0.0, 100.0)))


func _restart() -> void:
	get_tree().reload_current_scene()


func _setup_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.52, 0.82)
	sky_mat.sky_horizon_color = Color(0.78, 0.86, 0.95)
	sky_mat.ground_horizon_color = Color(0.78, 0.86, 0.95)
	sky_mat.ground_bottom_color = Color(0.6, 0.66, 0.75)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.86, 0.94)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30.0, 120.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
