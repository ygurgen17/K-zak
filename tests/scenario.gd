extends Node
## Senaryo testi: dur, in, kaz, odun kes, ateş yak, dinlen, ye, bin, eşya ve
## altın topla, market, ses ayarı, kurt saldırısı.
##   godot --path . --fixed-fps 60 -- --scenario [--shots=/tmp/shots]

var main: Node
var _fails := 0
var _msgs: Array[String] = []
var _picked := 0


func _ready() -> void:
	main = get_parent()
	EventBus.message.connect(func(m: String) -> void: _msgs.append(m))
	EventBus.item_picked.connect(func(_i: String, _a: int) -> void: _picked += 1)
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	print(("  ✓ " if cond else "  ✗ ") + msg)
	if not cond:
		_fails += 1


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, true).timeout


func _measure(p: Player, sec: float) -> float:
	p.energy.current = 20.0
	var e0: float = p.energy.current
	await _wait(sec)
	return (p.energy.current - e0) / sec


func _run() -> void:
	var p: Player = main.player
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.split("=")[1]

	# 1) Hareket halindeyken inilemez
	await _wait(3.0)
	p.toggle_mount()
	check(p.mounted, "hızlıyken tahtadan inilemiyor")

	# 2) Fren ile dur
	Input.action_press("brake")
	await _wait(4.0)
	Input.action_release("brake")
	check(p.can_dismount(), "frenle durdu, inilebilir")

	# 3) Ağacın dibine ışınla ve in
	var ci: int = main.world.chunk_index(400.0)
	var tree: Vector2 = main.world._trees[ci][0]
	var spot := Vector3(tree.x + 2.5, 0, tree.y)
	spot.y = main.terrain.height(spot.x, spot.z)
	p.physics.reset(spot, 0.0)
	p._last_pos = spot
	await _wait(0.3)
	p.toggle_mount()
	check(not p.mounted, "tahtadan indi")

	# 4) Dinlenme: açıkta az
	var r_open := await _measure(p, 2.0)
	check(r_open > 0.5 and r_open < 1.5, "açıkta az dinlenme (%.1f/sn)" % r_open)

	# 5) Kazmadan ateş yanmaz
	Profile.inventory[ItemDB.LIGHTER] = 1
	Profile.inventory[ItemDB.WOOD] = 1
	p.try_light_fire()
	check(_msgs[-1].begins_with("Önce kar kaz"), "çukursuz ateş yanmıyor")

	# 6) Kaz
	p.start_dig()
	check(p.action == "dig", "kazma başladı")
	await _wait(Player.DIG_TIME + 0.5)
	check(p.action == "" and get_tree().get_nodes_in_group("snow_pit").size() == 1, "çukur kazıldı")
	var r_pit := await _measure(p, 2.0)
	check(r_pit > r_open * 2.0, "çukurda orta dinlenme (%.1f/sn)" % r_pit)

	# 7) Odun kes: baltasız olmaz, baltayla olur
	Profile.owned["axe"] = false
	p.start_chop()
	check(_msgs[-1].begins_with("Balta yok"), "baltasız odun kesilemiyor")
	Profile.owned["axe"] = true
	var wood0: int = p.inventory.count(ItemDB.WOOD)
	p.start_chop()
	await _wait(Player.CHOP_TIME + 0.5)
	check(p.inventory.count(ItemDB.WOOD) == wood0 + 1, "baltayla odun kesildi")

	# 8) Ateş: çakmak + odun harcanır, hızlı dinlenme
	p.health.damage(50.0, "test")
	var hp0: float = p.health.current
	p.try_light_fire()
	check(get_tree().get_nodes_in_group("campfire").size() == 1, "ateş yandı")
	check(p.inventory.count(ItemDB.LIGHTER) == 0 and p.inventory.count(ItemDB.WOOD) == wood0, "çakmak ve odun harcandı")
	var r_fire := await _measure(p, 2.0)
	check(r_fire > r_pit * 1.5, "ateş başında hızlı dinlenme (%.1f/sn)" % r_fire)
	check(p.health.current > hp0 + 4.0, "ateş canı dolduruyor (%.0f → %.0f)" % [hp0, p.health.current])
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots + "/camp.png")

	# 9) Yemek ye
	Profile.inventory[ItemDB.FOOD] = 1
	var en1: float = p.energy.current
	p.use_item(ItemDB.FOOD)
	check(p.energy.current > en1 and p.inventory.count(ItemDB.FOOD) == 0, "yemek yendi, enerji arttı")

	# 10) Market
	Profile.gold = 100
	check(Profile.buy_item(ItemDB.FOOD) and Profile.gold == 85 and p.inventory.count(ItemDB.FOOD) == 1, "marketten besin alındı")
	check(Profile.buy_equipment("sled") == false, "yetersiz altınla kızak alınamıyor")
	Profile.gold = 500
	check(Profile.buy_equipment("sled") and Profile.owned["sled"], "kızak alındı")
	Profile.select_ride("sled")
	check(p.physics.misalign_limit > 10.0, "kızak fiziği uygulandı")
	var e_max0: float = p.energy.max_energy
	check(Profile.upgrade("energy") and p.energy.max_energy == e_max0 + 25.0, "enerji geliştirildi (+25)")
	check(Profile.upgrade("power") and p.physics.gas_accel > 4.0, "güç geliştirildi")
	main.hud.open_market()
	await _wait(0.3)
	check(main.hud.market.visible, "market ekranı açıldı")
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots + "/market.png")
	main.hud.market.visible = false

	# 11) Ses ayarı
	Profile.set_sound(false)
	check(AudioServer.is_bus_mute(0), "ses kapatıldı")
	Profile.set_sound(true)
	check(not AudioServer.is_bus_mute(0) and Sfx.streams.size() >= 17, "ses açık, %d ses yüklü" % Sfx.streams.size())

	# 12) Bin, kızakla kay, eşya ve altın topla
	p.toggle_mount()
	check(p.mounted, "kızağa bindi")
	var items: Array = main.pickups._items
	var it: Node3D = items[0]["node"]
	var before: int = main.pickups.remaining()
	p.physics.reset(Vector3(it.position.x, main.terrain.height(it.position.x, it.position.z - 6.0), it.position.z - 6.0), 0.0)
	p.physics.vel = Vector3(0, 0, 8)
	await _wait(1.5)
	check(main.pickups.remaining() == before - 1 and _picked >= 1, "eşya toplandı")
	var gold0 := Profile.gold
	var coins0: int = main.pickups.coins_remaining()
	var cp: Vector3 = main.pickups.first_coin_position()
	p.physics.reset(Vector3(cp.x, main.terrain.height(cp.x, cp.z - 5.0), cp.z - 5.0), 0.0)
	p.physics.vel = Vector3(0, 0, 8)
	await _wait(1.2)
	check(Profile.gold > gold0 and main.pickups.coins_remaining() < coins0, "altın toplandı (+%d)" % (Profile.gold - gold0))
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots + "/sled.png")

	# 13) Kurt: dururken saldırır, ateşten kaçar
	Input.action_press("brake")
	await _wait(4.0)
	Input.action_release("brake")
	p.toggle_mount()
	p.health.heal(100.0)
	var pp := p.physics.pos
	var wolf: Animal = main.wildlife.spawn(Animal.Kind.WOLF, pp + Vector3(12, 0, 4))
	var hp_w: float = p.health.current
	await _wait(4.0)
	check(p.health.current < hp_w, "kurt saldırdı (%.0f → %.0f)" % [hp_w, p.health.current])
	var fire := Campfire.new()
	main.add_child(fire)
	fire.global_position = pp + Vector3(0, 0, 1.5)
	await _wait(1.0)
	var hp_f: float = p.health.current
	await _wait(3.0)
	check(wolf.state == "flee" or wolf.state == "return", "kurt ateşten kaçıyor (%s)" % wolf.state)
	check(p.health.current >= hp_f, "ateş başında saldırı yok")

	print("SENARYO: %d hata" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
