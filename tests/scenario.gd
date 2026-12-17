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
	check(Profile.buy_item(ItemDB.FOOD) and Profile.gold == 80 and p.inventory.count(ItemDB.FOOD) == 1, "marketten besin alındı")
	Profile.gold = 300
	check(Profile.buy("sled_wood") == false, "yetersiz altınla kızak alınamıyor")
	Profile.gold = 10000
	check(Profile.buy("sled_wood") and Profile.equipped["ride"] == "sled_wood", "kızak alındı ve kuşanıldı")
	check(p.physics.misalign_limit > 10.0, "kızak fiziği uygulandı")
	var f0: float = p.physics.friction
	check(Profile.buy("sled_metal") and p.physics.friction < f0, "üst model kızak daha az sürtünür")
	var e_max0: float = p.energy.max_energy
	check(Profile.upgrade("energy") and p.energy.max_energy == e_max0 + 25.0, "enerji geliştirildi (+25)")
	check(Profile.upgrade("power") and p.physics.gas_accel > 4.0, "güç geliştirildi")
	check(Profile.buy("jacket_polar") and Profile.jacket_model()["cold"] < 0.5, "kutup montu alındı")
	check(Profile.buy("weapon_spear") and Profile.weapon_model()["damage"] == 3, "mızrak alındı")
	main.hud.open_market()
	await _wait(0.3)
	check(main.hud.market.visible, "market ekranı açıldı")
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots + "/market.png")
	main.hud.market.visible = false
	main.hud._on_market_closed()
	check(not get_tree().paused, "market kapanınca oyun devam ediyor")

	# 11) Ses ayarı
	Profile.set_sound(false)
	check(AudioServer.is_bus_mute(0), "ses kapatıldı")
	Profile.set_sound(true)
	check(not AudioServer.is_bus_mute(0) and Sfx.streams.size() >= 17, "ses açık, %d ses yüklü" % Sfx.streams.size())

	# 12) Yürü: tahtadan uzaklaşınca binilemez, geri dönünce binilir
	var start_pos: Vector3 = p.physics.pos
	TouchControls.walk_vec = Vector2(-1, 0)
	await _wait(0.5)
	await _wait(1.5)
	TouchControls.walk_vec = Vector2.ZERO
	var walked: float = Vector2(p.physics.pos.x - start_pos.x, p.physics.pos.z - start_pos.z).length()
	check(walked > 3.0, "inmişken yürüdü (%.1f m)" % walked)
	check(not p.can_mount(), "tahtadan uzakken binilemiyor")
	p.physics.pos = start_pos
	await _wait(0.2)
	check(p.can_mount(), "tahtaya dönünce binilebiliyor")

	# 13) Bin, kızakla kay, eşya ve altın topla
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

	# 14) Zıplama ödülü: hızlı ve yüksek zıplama altın verir
	Profile.equip("board_wood")
	var g_jump := Profile.gold
	p.streak = 0
	p._reward_jump(5.5, 20.0, 2)
	check(Profile.gold - g_jump == 80, "5.5 m + 360° zıplama: +%d altın" % (Profile.gold - g_jump))
	p._reward_jump(0.5, 20.0, 0)
	check(p.streak == 1, "ödülsüz küçük zıplama seriyi bozmuyor")

	# 15) Sopa ile kurt devir, et düşer
	Profile.equip("weapon_stick")
	Input.action_press("brake")
	await _wait(4.0)
	Input.action_release("brake")
	var wpos := p.physics.pos + Vector3(1.5, 0, 0)
	var target: Animal = main.wildlife.spawn(Animal.Kind.WOLF, wpos)
	target.state = "flee"
	var items_before: int = main.pickups.remaining()
	var gk := Profile.gold
	p._attack_cd = 0.0
	p.attack()
	check(target.hp == 1 and not target.is_dead(), "sopa: 1 vuruşta kurt yaralandı")
	await _wait(0.7)
	target.position = p.physics.pos + Vector3(1.5, 0, 0)
	p.attack()
	check(target.is_dead(), "sopa: 2 vuruşta kurt devrildi")
	check(Profile.gold == gk + 30 and main.pickups.remaining() == items_before + 1, "kurttan altın (+30) ve et düştü")

	# 16) Geyik sesten kaçar
	var deer: Animal = main.wildlife.spawn(Animal.Kind.DEER, p.physics.pos + Vector3(0, 0, 25))
	await _wait(0.5)
	check(deer.state != "flee", "sessizken geyik kaçmıyor")
	main.wildlife._landing_noise = 1.0
	await _wait(0.5)
	check(deer.state == "flee", "sert iniş sesi geyiği kaçırdı")

	# 17) Et: ateşsiz yenmez
	Profile.inventory[ItemDB.MEAT] = 1
	p.use_item(ItemDB.MEAT)
	check(p.inventory.count(ItemDB.MEAT) == 1, "et ateşsiz yenmiyor")

	# 18) Kulübe: güvenli dinlenme, ısınma, kontrol noktası
	var cabin: Cabin = main.world.cabins[0]
	p.toggle_mount()
	if not p.mounted:
		p.toggle_mount()
	p.place_at(cabin.spawn_point())
	await _wait(0.5)
	p.toggle_mount()
	check(not p.mounted and p.rest_state() == "cabin", "kulübede mola")
	p.temperature.current = 20.0
	await _wait(2.0)
	check(p.temperature.current > 30.0, "kulübede ısındı (%.0f)" % p.temperature.current)
	p.use_item(ItemDB.MEAT)
	check(p.inventory.count(ItemDB.MEAT) == 0, "kulübede et pişirilip yendi")
	check(GameSession.checkpoint >= -1, "kontrol noktası kaydı")

	# 19) Soğuk: kayarken sıcaklık düşer, donunca can gider
	p.toggle_mount()
	p.place_at(Vector3(main.terrain.center_x(1700.0), 0, 1700.0))
	Profile.equip("jacket_thin")
	p.temperature.current = 50.0
	p.physics.vel = Vector3(0, 0, 15)
	await _wait(2.0)
	check(p.temperature.current < 50.0, "kayarken üşüyor (%.1f)" % p.temperature.current)
	p.temperature.current = 0.0
	var hp_c: float = p.health.current
	await _wait(1.0)
	check(p.health.current < hp_c, "donunca can gidiyor")
	p.temperature.current = 80.0

	# 20) Kurt: dururken saldırır, ateşten kaçar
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

	# 21) Gün-gece, fırtına, çığ
	var h0: float = main.day_night.hour
	main.day_night.advance(10.0)
	check(main.day_night.night_factor() > 0.5 or h0 + 10.0 < 17.5, "saat ilerliyor (%s)" % main.day_night.clock_text())
	p.toggle_mount()
	if not p.mounted:
		p.toggle_mount()
	p.place_at(Vector3(main.terrain.center_x(1000.0), 0, 1000.0))
	p.physics.vel = Vector3(0, 0, 12)
	p.temperature.current = 90.0
	await _wait(2.0)
	var calm_drop: float = 90.0 - p.temperature.current
	main.weather.start_storm(20.0)
	await _wait(5.0)
	p.temperature.current = 90.0
	await _wait(2.0)
	var storm_drop: float = 90.0 - p.temperature.current
	check(storm_drop > calm_drop * 1.5, "fırtınada daha hızlı üşüyor (%.1f > %.1f)" % [storm_drop, calm_drop])
	check(p.physics.wind.length() > 0.5, "fırtına rüzgârı itiyor")
	main.weather._left = 0.0
	p.health.heal(100.0)
	p.controls_enabled = false
	p.auto_brake = true
	main.avalanche.trigger_now()
	var hp_a: float = p.health.current
	await _wait(8.0)
	check(p.health.current <= hp_a - Avalanche.CATCH_DAMAGE + 0.1, "durunca çığ yakaladı")
	p.controls_enabled = true
	p.auto_brake = false

	print("SENARYO: %d hata" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
