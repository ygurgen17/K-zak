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
