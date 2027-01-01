extends Node
## Görsel kontrol için ekran görüntüleri: -- --shots2 [--menu]
var main: Node

func _ready() -> void:
	main = get_parent()
	_run.call_deferred()

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % n)

func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _run() -> void:
	await _wait(0.5)
	if "--shotmodels" in OS.get_cmdline_user_args():
		main.hud.visible = false
		main.avalanche.process_mode = Node.PROCESS_MODE_DISABLED
		var pl: Player = main.player
		var t: TerrainGen = main.terrain
		var z0 := 260.0
		pl.place_at(Vector3(t.center_x(z0), 0, z0))
		pl.physics.vel = Vector3(0, 0, 6.0)
		var kinds := [Animal.Kind.WOLF, Animal.Kind.BEAR, Animal.Kind.DEER, Animal.Kind.BOAR, Animal.Kind.FOX, Animal.Kind.RABBIT]
		for i in kinds.size():
			var a: Animal = main.wildlife.spawn(kinds[i], Vector3(t.center_x(z0) - 7.5 + i * 3.0, 0, z0 + 9.0))
			a.state = "dead_test"
			a.rotation.y = PI * 0.5
		main.camera.snap()
		await _wait(1.2)
		await _snap("models_ride")
		main.camera.process_mode = Node.PROCESS_MODE_DISABLED
		var c: Camera3D = main.camera
		var pp := pl.physics.pos
		c.reparent(pl)
		c.position = Vector3(1.8, 1.3, 1.6)
		c.look_at(pl.global_position + pl.global_basis.y * 0.9)
		await _wait(0.5)
		await _snap("models_close")
		pl.physics.grabbing = true
		await _wait(0.3)
		await _snap("models_grab")
		c.reparent(main)
		var wolf: Animal = main.wildlife.animals[0]
		c.global_position = wolf.global_position + Vector3(2.5, 1.0, 2.0)
		c.look_at(wolf.global_position + Vector3(0, 0.5, 0))
		wolf.vel2 = Vector2(0, 3.0)
		await _wait(0.4)
		await _snap("models_wolf")
		get_tree().quit()
		return
	if "--shotfx" in OS.get_cmdline_user_args():
		Profile.graphics = 2
		main._apply_graphics()
		main.day_night.hour = 17.3
		var pl: Player = main.player
		var t: TerrainGen = main.terrain
		main.avalanche.process_mode = Node.PROCESS_MODE_DISABLED
		main.hud.visible = false
		main.state = Main.State.ENDED
		var lk: Vector4 = t.lake
		pl.place_at(Vector3(lk.x - 12.0, 0, lk.y - 45.0))
		pl.physics.heading = atan2(12.0, 45.0)
		main.camera.snap()
		await _wait(1.5)
		await _snap("fx_lake")
		main.state = Main.State.PLAYING
		pl.place_at(Vector3(t.center_x(300.0), 0, 300.0))
		pl.physics.vel = Vector3(0, 0, 18.0)
		main.day_night.hour = 11.0
		main.camera.snap()
		await _wait(1.0)
		await _snap("fx_day")
		get_tree().quit()
		return
	if "--shotjourney" in OS.get_cmdline_user_args():
		var pl: Player = main.player
		var t: TerrainGen = main.terrain
		var lg: Vector4 = main.world.logs[0]
		var z0 := lg.y - 22.0
		pl.place_at(Vector3(t.center_x(z0), 0, z0))
		pl.physics.heading = atan(t._center_slope(z0))
		pl.physics.vel = Vector3(0, 0, 0.1)
		main.camera.snap()
		await _wait(1.2)
		await _snap("journey_log")
		get_tree().quit()
		return
	if "--shotcabin" in OS.get_cmdline_user_args():
		var pl: Player = main.player
		var cab: Cabin = main.world.cabins[0]
		pl.place_at(cab.spawn_point())
		await _wait(0.3)
		pl.toggle_mount()
		main.enter_cabin()
		main.hud.cabin_ui._select("elder")
		await _wait(1.0)
		await _snap("inside")
		main.exit_cabin()
		Profile.gold = 2000
		Profile.buy("ski_basic")
		pl.toggle_mount()
		pl.place_at(Vector3(main.terrain.center_x(700.0), 0, 700.0))
		pl.physics.vel = Vector3(0, 0, 12)
		await _wait(2.0)
		await _snap("ski")
		get_tree().quit()
		return
	if main.state == main.State.MENU:
		await _snap("menu")
		main.hud._start(GameSession.level_index)
	await _wait(4.0)
	var p: Player = main.player
	if main.yeti:
		# Yeti'yi kameranın önüne al
		var y: Yeti = main.yeti
		y.active = false
		y.position = p.physics.pos + Vector3(-3, 0, 14)
		y.position.y = main.terrain.height(y.position.x, y.position.z)
		y.rotation.y = PI
		var w: Animal = main.wildlife.spawn(Animal.Kind.WOLF, p.physics.pos + Vector3(4, 0, 10))
		w.rotation.y = PI
		main.wildlife.active = false
		p.controls_enabled = false
		p.auto_brake = true
		await _wait(1.5)
		await _snap("yeti")
	else:
		var d: Animal = main.wildlife.spawn(Animal.Kind.DEER, p.physics.pos + Vector3(-3, 0, 12))
		var d2: Animal = main.wildlife.spawn(Animal.Kind.DEER, p.physics.pos + Vector3(1, 0, 14))
		main.wildlife.active = false
		d.rotation.y = 1.2
		d2.rotation.y = 2.0
		p.controls_enabled = false
		p.auto_brake = true
		await _wait(2.0)
		await _snap("deer")
		Profile.gold = 3000
		main.hud.open_market()
		await _wait(0.5)
		(main.hud.market.get_child(1).get_child(0).get_child(1) as ScrollContainer).scroll_vertical = 520
		await _wait(0.5)
		await _snap("market")
		main.hud.market.visible = false
		main.hud._on_market_closed()
		main.day_night.advance(9.0)
		main.weather.start_storm(30.0)
		await _wait(6.0)
		await _snap("storm")
	get_tree().quit()
