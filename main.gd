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
var day_night: DayNight
var weather: Weather
var avalanche: Avalanche
var quests: QuestTracker
var interior: CabinInterior
var _inside_cabin: Cabin
var progress: Progress
var _sun: DirectionalLight3D
var _music_t := 0.0
var ghost: Ghost
var level: Dictionary


func _ready() -> void:
	level = GameSession.level()
	TerrainGen.LENGTH = level.get("length", 2400.0)
	terrain = TerrainGen.new(level["seed"])
	terrain.ice_bias = level.get("ice_bias", 0.0)
	_setup_environment()

	hud = Hud.new()
	hud.restart_requested.connect(_restart)
	hud.level_requested.connect(_go_to_level)
	hud.start_requested.connect(_on_menu_start)
	hud.endless_requested.connect(start_endless)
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
	world.streaming = level.get("endless", false)
	add_child(world)
	await world.generate_all(hud.set_loading)

	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.setup(terrain, world)
	player.level_cold = level["cold"]
	player.day_night = day_night
	var trail := SnowTrail.new()
	trail.player = player
	add_child(trail)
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
	pickups.lazy = level.get("endless", false)
	pickups.min_z = start_z + 10.0
	pickups.setup(terrain, world, player)

	wildlife = Wildlife.new()
	wildlife.name = "Wildlife"
	wildlife.lazy = level.get("endless", false)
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
		yeti.boss = level.get("boss", false)
		yeti.speed_mult = level.get("yeti_speed", 1.0)
		hud.yeti = yeti
		yeti.boss_defeated.connect(func() -> void:
			if state == State.PLAYING:
				_on_finished())

	weather = Weather.new()
	weather.name = "Weather"
	add_child(weather)
	weather.setup(player, day_night, camera, level.get("storm_interval", 0.0), level["seed"])
	avalanche = Avalanche.new()
	avalanche.name = "Avalanche"
	add_child(avalanche)
	var av: Array[float] = []
	for z in level.get("avalanches", []):
		if z > player.physics.pos.z + 50.0:
			av.append(z)
	avalanche.setup(terrain, player, av)
	hud.day_night = day_night
	hud.avalanche = avalanche

	quests = QuestTracker.new()
	quests.name = "Quests"
	add_child(quests)
	progress = Progress.new()
	progress.name = "Progress"
	add_child(progress)
	progress.player = player
	quests.completed.connect(progress.quest_done)
	if not level.get("endless", false) and not GameSession.respawn:
		ghost = Ghost.new()
		ghost.name = "Ghost"
		add_child(ghost)
		ghost.setup(player, str(GameSession.level_index))
	interior = CabinInterior.new()
	interior.name = "Interior"
	add_child(interior)
	hud.enter_cabin_requested.connect(enter_cabin)
	hud.settings_changed.connect(_apply_graphics)
	_apply_graphics()
	hud.cabin_ui.player = player
	hud.cabin_ui.quests = quests
	hud.cabin_ui.map_text = _map_text
	hud.cabin_ui.exit_requested.connect(exit_cabin)
	hud.cabin_ui.sleep_requested.connect(sleep)
	hud.cabin_ui.save_requested.connect(_save_at_cabin)

	camera.target = player
	camera.snap()
	hud.bind(player, terrain)
	hud.hide_loading()

	# Menüdeyken zaman, hava ve çığ durur
	for n: Node in [weather, avalanche, day_night]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	Sfx.set_music("calm")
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


## Grafik ayarı: gölge, kenar yumuşatma, görüş mesafesi.
func _apply_graphics() -> void:
	var g := Profile.graphics
	_sun.shadow_enabled = g > 0
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][g]
	world.set_view([300.0, 520.0, 700.0][g], [220.0, 360.0, 480.0][g])
	_sun.directional_shadow_max_distance = [40.0, 70.0, 110.0][g]


## Müzik: tehlikede takip müziği, değilse sakin.
func _update_music(delta: float) -> void:
	_music_t -= delta
	if _music_t > 0.0:
		return
	_music_t = 0.5
	var danger := avalanche.active or (yeti != null and yeti.active and yeti.distance < 60.0)
	if not danger:
		for a in wildlife.animals:
			if is_instance_valid(a) and a.state == "chase" and a.position.distance_to(player.physics.pos) < 35.0:
				danger = true
				break
	Sfx.set_music("chase" if danger else "calm")


func _begin() -> void:
	state = State.PLAYING
	player.controls_enabled = true
	wildlife.active = true
	if yeti:
		yeti.active = true
	weather.process_mode = Node.PROCESS_MODE_INHERIT
	avalanche.process_mode = Node.PROCESS_MODE_INHERIT
	day_night.process_mode = Node.PROCESS_MODE_INHERIT
	EventBus.message.emit(level["name"] if not GameSession.respawn else "Kulübeden devam")
	GameSession.respawn = false
	EventBus.hint.emit("steer", "Sol yarıda sağa-sola sürükle: dönüş. GAZ: hızlan, FREN: yavaşla")
	if level["yeti"]:
		EventBus.hint.emit("yeti", "Yeti peşinde! Hızını koru, kulübeler güvenli")


# ---------------------------------------------------------------- Kulübe içi

func enter_cabin() -> void:
	var c := player.near_cabin()
	if c == null or player.mounted:
		return
	_inside_cabin = c
	player.inside = true
	player.action = ""
	hud.inside = true
	hud._game_root.visible = false
	interior.camera.current = true
	hud.cabin_ui.open()
	Sfx.play("click", -4.0)
	EventBus.hint.emit("inside", "Kulübede: yatakta uyu, ocakta pişir, dağcıdan görev al, tahtanı tamir et")


func exit_cabin() -> void:
	player.inside = false
	hud.inside = false
	hud.cabin_ui.visible = false
	hud._game_root.visible = true
	hud.touch.visible = true
	camera.current = true
	_inside_cabin = null


## Uyku: zaman ilerler, enerji / can / sıcaklık dolar.
func sleep(hours: int) -> void:
	day_night.advance(hours)
	player.energy.restore(12.0 * hours)
	player.health.heal(6.0 * hours)
	player.temperature.change(100.0)
	player.rest_sleep(hours)
	EventBus.message.emit("%d saat uyudun. Saat %s" % [hours, day_night.clock_text()])
	Sfx.play("click", -4.0)


func _save_at_cabin() -> void:
	if _inside_cabin:
		GameSession.checkpoint = maxi(GameSession.checkpoint, _inside_cabin.index)
		GameSession.checkpoint_time = run_time
	Profile.save_now()
	EventBus.message.emit("Kaydedildi")


## Harita panosu: sonraki kulübe, bitiş ve önündeki tehlikeler.
func _map_text() -> String:
	var z := player.physics.pos.z
	var lines: Array[String] = []
	var next_cabin := ""
	for c in world.cabins:
		if c.global_position.z > z + 20.0:
			next_cabin = "Sonraki kulübe: %d m" % int(c.global_position.z - z)
			break
	lines.append(next_cabin if next_cabin != "" else "Sonraki kulübe yok: bitişe yakınsın")
	lines.append("Bitişe kalan: %d m" % int(maxf(0.0, TerrainGen.LENGTH - z)))
	var wolves := 0
	var bears := 0
	var deer := 0
	for a in wildlife.animals:
		if not is_instance_valid(a) or a.is_dead():
			continue
		if a.position.z > z and a.position.z < z + 500.0:
			match a.kind:
				Animal.Kind.WOLF:
					wolves += 1
				Animal.Kind.BEAR:
					bears += 1
				Animal.Kind.DEER:
					deer += 1
	lines.append("Önündeki 500 m: %d kurt, %d ayı, %d geyik" % [wolves, bears, deer])
	for t in avalanche.triggers:
		if t > z and t < z + 800.0:
			lines.append("Uyarı: %d m ileride çığ bölgesi" % int(t - z))
	if weather.interval > 0.0:
		lines.append("Fırtına: %s" % ("şu an sürüyor" if weather.storming else "yaklaşık %d sn sonra" % int(maxf(0.0, weather._timer))))
	for c in terrain.caves:
		if c.y > z and c.y < z + 1500.0:
			lines.append("Mağara: %d m ileride (%s duvarda), hazine var" % [int(c.y - z), "sol" if c.z > 0.0 else "sağ"])
			break
	for f in terrain.forks:
		if f.x > z and f.x < z + 1500.0:
			lines.append("Yol ayrımı: %d m ileride (solda riskli, sağda güvenli)" % int(f.x - z))
			break
	lines.append("Saat: %s" % day_night.clock_text())
	return "\n".join(lines)


func _on_menu_start(index: int) -> void:
	GameSession.show_menu = false
	if index != GameSession.level_index or GameSession.endless:
		GameSession.endless = false
		_go_to_level(index)
		return
	_begin()


func _physics_process(delta: float) -> void:
	if state != State.PLAYING:
		return
	run_time += delta
	hud.set_time(run_time)
	_update_music(delta)
	Animal.night = day_night.night_factor()
	world.stream(player.physics.pos.z)
	_check_cabins()
	_check_hints()
	if level.get("endless", false):
		_endless_tick()
	elif level.get("boss", false) and yeti and not yeti.defeated:
		# Boss yenilmeden çıkış yok: bitişte görünmez duvar
		if player.physics.pos.z > TerrainGen.LENGTH - 350.0:
			EventBus.hint.emit("boss", "Yeti'yi yenmeden çıkamazsın! İn, kapan kur; Yeti kapana kısılınca VUR (6 vuruş)")
		if player.physics.pos.z > TerrainGen.LENGTH + 120.0:
			player.physics.pos.z = TerrainGen.LENGTH + 120.0
			player.physics.vel.z = minf(player.physics.vel.z, 0.0)
	elif player.physics.pos.z >= TerrainGen.LENGTH:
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
	Profile.add_xp(80 * (GameSession.level_index + 1))
	var stars := progress.finish_level(GameSession.level_index, run_time)
	var ghost_rec := ghost != null and ghost.finish(run_time)
	Profile.unlock_level(GameSession.level_index + 1)
	Sfx.play("buy", -2.0)
	var t := int(run_time)
	var goals: Array = Progress.STAR_GOALS[GameSession.level_index]
	var body := "%s\nSüre %02d:%02d%s   ·   Kazanılan altın %d\nBölüm ödülü: +%d altın\n(★ bitir · ★ %d sn altı · ★ %d altın)" % [
		Progress.star_text(stars), t / 60, t % 60, "  (YENİ REKOR)" if ghost_rec else "", progress.run_gold, reward, int(goals[0]), goals[1]]
	GameSession.checkpoint = -1
	if GameSession.has_next():
		var next_name: String = GameSession.LEVELS[GameSession.level_index + 1]["name"]
		hud.show_end("Bölüm tamamlandı!", body + "\nSıradaki: " + next_name, [["Sonraki bölüm", _next_level], ["Market", hud.open_market], ["Bu bölümü tekrar oyna", _restart]])
	else:
		hud.show_end("Tüm bölümler bitti!", body, [["Baştan başla", _go_to_level.bind(0)], ["Market", hud.open_market], ["Bu bölümü tekrar oyna", _restart]])


var _next_milestone := 500.0


## Sonsuz mod: her 500 m'de ödül.
func _endless_tick() -> void:
	var z := player.physics.pos.z
	if z >= _next_milestone:
		var bonus := 25 + int(_next_milestone / 500.0) * 5
		Profile.add_gold(bonus)
		Profile.add_xp(30)
		EventBus.message.emit("%d m! +%d altın" % [int(_next_milestone), bonus])
		Sfx.play("coin", -2.0)
		_next_milestone += 500.0


func _on_died() -> void:
	if state == State.ENDED:
		return
	if level.get("endless", false):
		state = State.ENDED
		player.controls_enabled = false
		wildlife.active = false
		var dist := player.physics.pos.z
		var rec := Profile.record_distance(dist)
		if dist >= 5000.0:
			progress.unlock("marathon")
		hud.show_end("Sonsuz mod bitti", "Mesafe: %d m%s\nEn iyi: %d m" % [int(dist), "   ·   YENİ REKOR!" if rec else "", int(Profile.best_distance)],
			[["Tekrar", _restart], ["Market", hud.open_market], ["Ana menü", _to_menu]])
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
	player.needs.hunger = c.get("hunger", 100.0)
	player.needs.thirst = c.get("thirst", 100.0)
	player.needs.sleep = c.get("sleep", 100.0)
	GameSession.carry = {}


func _next_level() -> void:
	GameSession.reset_run()
	GameSession.carry = {
		"health": maxf(player.health.current, 30.0),
		"energy": maxf(player.energy.current, 30.0),
		"temperature": maxf(player.temperature.current, 50.0),
		"hunger": maxf(player.needs.hunger, 40.0),
		"thirst": maxf(player.needs.thirst, 40.0),
		"sleep": maxf(player.needs.sleep, 40.0),
	}
	GameSession.level_index += 1
	get_tree().paused = false
	get_tree().reload_current_scene()


func _to_menu() -> void:
	GameSession.reset_run()
	GameSession.show_menu = true
	GameSession.endless = false
	get_tree().paused = false
	get_tree().reload_current_scene()


func start_endless() -> void:
	if Profile.unlocked < 1:
		EventBus.message.emit("Sonsuz mod için 1. bölümü bitir")
		return
	GameSession.reset_run()
	GameSession.show_menu = false
	GameSession.endless = true
	get_tree().paused = false
	get_tree().reload_current_scene()


func _go_to_level(index: int) -> void:
	GameSession.endless = false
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


func _setup_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	_sun = sun
	day_night = DayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	day_night.setup(level.get("start_hour", 10.0), sun, env, sky_mat)
