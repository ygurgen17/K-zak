extends Node3D
## Oyunun giriş noktası: dünyayı kurar, oyuncu/kamera/arayüzü bağlar,
## ana menüyü, kontrol noktalarını ve koşu durumunu yönetir.

enum State { LOADING, MENU, PLAYING, ENDED }

var state := State.LOADING
var run_time := 0.0

var terrain: TerrainGen
var world: World
var player: Player
var camera: FollowCamera
var hud: Hud
var pickups: Pickups
var wildlife: Wildlife
var yeti: Yeti
var level: Dictionary


func _ready() -> void:
	level = GameSession.level()
	terrain = TerrainGen.new(level["seed"])
	_setup_environment(level["dusk"], level["night"])

	hud = Hud.new()
	hud.restart_requested.connect(_restart)
	hud.level_requested.connect(_go_to_level)
	hud.start_requested.connect(_on_menu_start)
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
	player.level_cold = level["cold"]
	player.health.died.connect(_on_died)

	var start_z := -INF
	if GameSession.respawn and GameSession.checkpoint >= 0:
		var cabin: Cabin = world.cabins[GameSession.checkpoint]
		player.place_at(cabin.spawn_point())
		start_z = cabin.global_position.z
		run_time = GameSession.checkpoint_time
	_apply_carry()

	pickups = Pickups.new()
	pickups.name = "Pickups"
	add_child(pickups)
	pickups.spacing = level["pickup_spacing"]
	pickups.min_z = start_z + 10.0
	pickups.setup(terrain, world, player)

	wildlife = Wildlife.new()
	wildlife.name = "Wildlife"
	add_child(wildlife)
	wildlife.setup(terrain, world, player, pickups, level)
	player.wildlife = wildlife

	if level["yeti"]:
		yeti = Yeti.new()
		yeti.name = "Yeti"
		yeti.add_to_group("yeti")
		add_child(yeti)
		var p := player.physics.pos
		yeti.setup(terrain, player, Vector3(p.x, 0, p.z - 70.0))
		hud.yeti = yeti

	camera.target = player
	camera.snap()
	hud.bind(player, terrain)
	hud.hide_loading()

	if GameSession.show_menu:
		state = State.MENU
		player.controls_enabled = false
		wildlife.active = false
		hud.show_menu()
	else:
		_begin()

	if "--autoplay" in OS.get_cmdline_user_args():
		add_child(load("res://tests/autoplay.gd").new())
	if "--scenario" in OS.get_cmdline_user_args():
		add_child(load("res://tests/scenario.gd").new())
	if "--yetitest" in OS.get_cmdline_user_args():
		add_child(load("res://tests/yeti_test.gd").new())
	if "--menutest" in OS.get_cmdline_user_args():
		add_child(load("res://tests/menu_test.gd").new())
	if "--shots2" in OS.get_cmdline_user_args():
		add_child(load("res://tests/shots.gd").new())


func _begin() -> void:
	state = State.PLAYING
	player.controls_enabled = true
	wildlife.active = true
	if yeti:
		yeti.active = true
	EventBus.message.emit(level["name"] if not GameSession.respawn else "Kulübeden devam")
	GameSession.respawn = false
	EventBus.hint.emit("steer", "Sol yarıda sağa-sola sürükle: dönüş. GAZ: hızlan, FREN: yavaşla")
	if level["yeti"]:
		EventBus.hint.emit("yeti", "Yeti peşinde! Hızını koru, kulübeler güvenli")


func _on_menu_start(index: int) -> void:
	GameSession.show_menu = false
	if index != GameSession.level_index:
		_go_to_level(index)
		return
	_begin()


func _physics_process(delta: float) -> void:
	if state != State.PLAYING:
		return
	run_time += delta
	hud.set_time(run_time)
	_check_cabins()
	_check_hints()
	if player.physics.pos.z >= TerrainGen.LENGTH:
		_on_finished()


## Kulübeyi geçince kontrol noktası kaydedilir.
func _check_cabins() -> void:
	for c in world.cabins:
		if c.index > GameSession.checkpoint and player.physics.pos.z > c.global_position.z:
			GameSession.checkpoint = c.index
			GameSession.checkpoint_time = run_time
			EventBus.checkpoint_reached.emit(c.index)
		if Vector2(c.global_position.x - player.physics.pos.x, c.global_position.z - player.physics.pos.z).length() < 40.0:
			EventBus.hint.emit("cabin", "Kulübe: dur ve in. Güvenli dinlenme, ısınma ve market")


func _check_hints() -> void:
	var p := player.physics.pos
	for k in terrain.kickers:
		if k.y - p.z > 0.0 and k.y - p.z < 70.0:
			EventBus.hint.emit("kicker", "Rampadan zıpla: yükseklik altın kazandırır. Havada çubuğu sağa-sola çek: dönüş, yukarı-aşağı: takla (×3 altın)")
			break


func _on_finished() -> void:
	state = State.ENDED
	player.controls_enabled = false
	player.auto_brake = true
	wildlife.active = false
	if yeti:
		yeti.active = false
	EventBus.run_finished.emit(run_time)
	var reward := 100 * (GameSession.level_index + 1)
	Profile.add_gold(reward)
	Profile.unlock_level(GameSession.level_index + 1)
	Sfx.play("buy", -2.0)
	var t := int(run_time)
	var body := "Süre %02d:%02d   ·   Can %d   ·   Enerji %d\nBölüm ödülü: +%d altın" % [t / 60, t % 60, int(ceil(player.health.current)), int(ceil(player.energy.current)), reward]
	GameSession.checkpoint = -1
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
	if yeti:
		yeti.active = false
	var done := player.physics.pos.z / TerrainGen.LENGTH * 100.0
	var body := "Yolun %%%d kadarını indin.\nTopladığın altınlar ve eşyalar sende kaldı." % int(clampf(done, 0.0, 100.0))
	var buttons: Array = []
	if GameSession.checkpoint >= 0:
		buttons.append(["Kulübe %d'den devam" % (GameSession.checkpoint + 1), _respawn])
	buttons.append(["Baştan başla", _restart])
	buttons.append(["Market", hud.open_market])
	hud.show_end("Bayıldın", body, buttons)


func _respawn() -> void:
	GameSession.respawn = true
	GameSession.carry = {"health": 60.0, "energy": 60.0, "temperature": 80.0}
	get_tree().paused = false
	get_tree().reload_current_scene()


## Önceki bölümden / kontrol noktasından taşınan durum.
func _apply_carry() -> void:
	var c := GameSession.carry
	if c.is_empty():
		return
	player.health.current = c["health"]
	player.energy.current = c["energy"]
	player.temperature.current = c.get("temperature", TemperatureComponent.MAX)
	GameSession.carry = {}


func _next_level() -> void:
	GameSession.reset_run()
	GameSession.carry = {
		"health": maxf(player.health.current, 30.0),
		"energy": maxf(player.energy.current, 30.0),
		"temperature": maxf(player.temperature.current, 50.0),
	}
	GameSession.level_index += 1
	get_tree().paused = false
	get_tree().reload_current_scene()


func _go_to_level(index: int) -> void:
	if index > Profile.unlocked:
		EventBus.message.emit("Bu bölüm kilitli")
		return
	GameSession.reset_run()
	GameSession.show_menu = false
	GameSession.level_index = index
	get_tree().paused = false
	get_tree().reload_current_scene()


func _restart() -> void:
	GameSession.reset_run()
	GameSession.show_menu = false
	get_tree().paused = false
	get_tree().reload_current_scene()


func _setup_environment(dusk: bool, night: bool) -> void:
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
	if night:
		# Ay ışığı: soğuk mavi, karanlık, yoğun sis.
		sky_mat.sky_top_color = Color(0.03, 0.05, 0.12)
		sky_mat.sky_horizon_color = Color(0.18, 0.22, 0.35)
		sky_mat.ground_horizon_color = Color(0.15, 0.18, 0.28)
		sky_mat.ground_bottom_color = Color(0.08, 0.1, 0.16)
		env.ambient_light_energy = 0.35
		env.fog_light_color = Color(0.2, 0.25, 0.38)
		env.fog_density = 0.008
		sun.rotation_degrees = Vector3(-35.0, 140.0, 0.0)
		sun.light_color = Color(0.6, 0.7, 1.0)
		sun.light_energy = 0.55
	elif dusk:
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
