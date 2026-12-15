extends Node3D
## Oyunun giriş noktası: dünyayı kurar, oyuncu/kamera/arayüzü bağlar
## ve koşu durumunu (oynanıyor / bitti / öldü) yönetir.

enum State { LOADING, PLAYING, ENDED }

var state := State.LOADING
var run_time := 0.0

var terrain: TerrainGen
var world: World
var player: Player
var camera: FollowCamera
var hud: Hud
var pickups: Pickups
var wildlife: Wildlife
var level: Dictionary


func _ready() -> void:
	level = GameSession.level()
	terrain = TerrainGen.new(level["seed"])
	_setup_environment(level["dusk"])

	hud = Hud.new()
	hud.restart_requested.connect(_restart)
	hud.level_requested.connect(_go_to_level)
	add_child(hud)
	hud.set_level_name(level["name"])

	camera = FollowCamera.new()
	camera.terrain = terrain
	add_child(camera)
	camera.current = true

	world = World.new()
	world.name = "World"
	world.terrain = terrain
	world.forest_bias = level["forest_bias"]
	add_child(world)
	await world.generate_all(hud.set_loading)

	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.setup(terrain, world)
	player.health.died.connect(_on_died)
	_apply_carry()

	pickups = Pickups.new()
	pickups.name = "Pickups"
	add_child(pickups)
	pickups.spacing = level["pickup_spacing"]
	pickups.setup(terrain, world, player)

	wildlife = Wildlife.new()
	wildlife.name = "Wildlife"
	add_child(wildlife)
	wildlife.setup(terrain, player, level)

	camera.target = player
	camera.snap()
	hud.bind(player, terrain)
	hud.hide_loading()
	state = State.PLAYING
	EventBus.message.emit(level["name"])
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
	wildlife.active = false
	EventBus.run_finished.emit(run_time)
	var reward := 50 * (GameSession.level_index + 1)
	Profile.add_gold(reward)
	Sfx.play("buy", -2.0)
	var t := int(run_time)
	var body := "Süre %02d:%02d   ·   Can %d   ·   Enerji %d\nBölüm ödülü: +%d altın" % [t / 60, t % 60, int(ceil(player.health.current)), int(ceil(player.energy.current)), reward]
	if GameSession.has_next():
		var next_name: String = GameSession.LEVELS[GameSession.level_index + 1]["name"]
		hud.show_end("Bölüm tamamlandı!", body + "\nSıradaki: " + next_name, [["Sonraki bölüm", _next_level], ["Market", hud.open_market], ["Bu bölümü tekrar oyna", _restart]])
	else:
		hud.show_end("Tüm bölümler bitti!", body, [["Baştan başla", _go_to_level.bind(0)], ["Market", hud.open_market], ["Bu bölümü tekrar oyna", _restart]])


func _on_died() -> void:
	if state == State.ENDED:
		return
	state = State.ENDED
	player.controls_enabled = false
	wildlife.active = false
	var done := player.physics.pos.z / TerrainGen.LENGTH * 100.0
	hud.show_end("Bayıldın", "Yolun %%%d kadarını indin.\nTopladığın altınlar ve eşyalar sende kaldı." % int(clampf(done, 0.0, 100.0)), [["Tekrar dene", _restart], ["Market", hud.open_market]])


## Önceki bölümden taşınan can, enerji ve eşyaları uygular.
func _apply_carry() -> void:
	var c := GameSession.carry
	if c.is_empty():
		return
	player.health.current = c["health"]
	player.energy.current = c["energy"]
	GameSession.carry = {}


func _next_level() -> void:
	GameSession.carry = {
		"health": maxf(player.health.current, 30.0),
		"energy": maxf(player.energy.current, 30.0),
	}
	GameSession.level_index += 1
	get_tree().paused = false
	get_tree().reload_current_scene()


func _go_to_level(index: int) -> void:
	GameSession.carry = {}
	GameSession.level_index = index
	get_tree().paused = false
	get_tree().reload_current_scene()


func _restart() -> void:
	GameSession.carry = {}
	get_tree().paused = false
	get_tree().reload_current_scene()


func _setup_environment(dusk: bool) -> void:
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
	if dusk:
		# Gün batımı: alçak turuncu güneş, koyu gökyüzü, yoğun sis.
		sky_mat.sky_top_color = Color(0.16, 0.18, 0.38)
		sky_mat.sky_horizon_color = Color(0.95, 0.58, 0.38)
		sky_mat.ground_horizon_color = Color(0.85, 0.55, 0.45)
		sky_mat.ground_bottom_color = Color(0.35, 0.3, 0.38)
		env.ambient_light_energy = 0.4
		env.fog_light_color = Color(0.62, 0.5, 0.55)
		env.fog_density = 0.006
		sun.rotation_degrees = Vector3(-12.0, 110.0, 0.0)
		sun.light_color = Color(1.0, 0.62, 0.38)
		sun.light_energy = 1.0
	add_child(sun)
