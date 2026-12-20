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

	Profile.xp_enabled = false  # Seviye ödülleri altın kontrollerini bozmasın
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
	check(storm_drop > calm_drop * 1.2, "fırtınada daha hızlı üşüyor (%.1f > %.1f)" % [storm_drop, calm_drop])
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

	# 22) Kulübe içi
	var cab: Cabin = main.world.cabins[1]
	p.place_at(cab.spawn_point())
	await _wait(0.3)
	if p.mounted:
		p.toggle_mount()
	main.enter_cabin()
	check(p.inside and main.hud.cabin_ui.visible and main.interior.camera.current, "kulübeye girildi")
	var h_before: float = main.day_night.hour
	p.energy.current = 10.0
	p.needs.sleep = 10.0
	main.sleep(4)
	check(p.energy.current > 50.0 and p.needs.sleep > 60.0, "uyuyunca enerji ve uyku doldu")
	check(absf(fposmod(main.day_night.hour - h_before, 24.0) - 4.0) < 0.2, "uyurken 4 saat geçti")
	Profile.inventory[ItemDB.MEAT] = 1
	p.needs.hunger = 20.0
	main.hud.cabin_ui._cook(ItemDB.MEAT, 60.0, 25.0)
	check(p.needs.hunger > 70.0 and p.inventory.count(ItemDB.MEAT) == 0, "ocakta et pişirilip yendi")
	Profile.inventory[ItemDB.WOOD] = 3
	main.hud.cabin_ui._stash(ItemDB.WOOD, true)
	check(Profile.stash.get(ItemDB.WOOD, 0) >= 1 and p.inventory.count(ItemDB.WOOD) == 2, "sandığa odun bırakıldı")
	main.hud.cabin_ui._stash(ItemDB.WOOD, false)
	check(p.inventory.count(ItemDB.WOOD) == 3, "sandıktan geri alındı")
	main.quests.accept({"id": "wood", "text": "2 odun", "need": 2, "reward": 80, "progress": 0})
	var gq := Profile.gold
	check(main.quests.turn_in(p) and Profile.gold == gq + 80 and p.inventory.count(ItemDB.WOOD) == 1, "dağcı görevi teslim edildi (+80)")
	Profile.durability[Profile.equipped["ride"]] = 10.0
	Profile.inventory[ItemDB.WOOD] = 2
	main.hud.cabin_ui._repair(true)
	check(Profile.ride_durability() == 100.0, "tamir tezgâhında onarıldı")
	check(main._map_text().contains("Bitişe kalan"), "harita bilgisi")
	main.hud.cabin_ui._select("map")
	await _wait(0.5)
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots + "/inside.png")
	Profile.owned["canteen"] = true
	Profile.owned["thermos"] = true
	Profile.inventory[ItemDB.WATER] = 0
	p.melt_snow()
	await _wait(3.5)
	check(p.inventory.count(ItemDB.WATER) == 3, "kulübede kar eritildi: 3 su")
	p.brew_tea()
	await _wait(3.0)
	check(p.inventory.count(ItemDB.TEA) == 1 and p.inventory.count(ItemDB.WATER) == 2, "çay demlendi")
	main.exit_cabin()
	check(not p.inside and main.camera.current, "kulübeden çıkıldı")

	# 23) İhtiyaçlar, yara, ağırlık
	p.needs.thirst = 20.0
	p.use_item(ItemDB.WATER)
	check(p.needs.thirst > 60.0, "su içildi")
	p.temperature.current = 40.0
	p.use_item(ItemDB.TEA)
	check(p.temperature.current > 70.0, "sıcak çay ısıttı")
	p.needs.injure("leg")
	p.apply_loadout()
	check(p.physics.gas_accel < 4.0 * (1.0 + 0.25 * Profile.upgrade_level("power")) - 0.1, "bacak yarası yavaşlatıyor")
	Profile.inventory[ItemDB.BANDAGE] = 1
	p.use_item(ItemDB.BANDAGE)
	p.apply_loadout()
	check(p.needs.injury == "", "sargı yarayı iyileştirdi")
	var h0n: float = p.needs.hunger
	await _wait(3.0)
	check(p.needs.hunger < h0n, "zamanla acıkıyor")
	Profile.inventory[ItemDB.WOOD] = 20
	Profile.gold = 1000
	check(not Profile.buy_item(ItemDB.FOOD), "çanta doluyken satın alınamıyor")
	Profile.inventory[ItemDB.WOOD] = 0

	# 24) Kayak, grab, yıldız, başarım, günlük görev, hayalet
	Profile.gold = 5000
	check(Profile.buy("ski_basic") and Profile.riding_ski() and p.physics.edge_grip >= 10.0, "kayak alındı, kayak fiziği uygulandı")
	Profile.equip("board_wood")
	var gg := Profile.gold
	p.streak = 0
	p._reward_jump(3.5, 15.0, 0, 0, true)
	check(Profile.gold - gg == 30, "grab ödülü ×1.5 (+%d)" % (Profile.gold - gg))
	check(Profile.achievements.get("first_flip", false) == false, "takla başarımı henüz yok")
	p._reward_jump(3.5, 15.0, 0, 1, false)
	check(Profile.achievements.get("first_flip", false), "takla başarımı açıldı")
	main.progress.run_gold = 500
	var st: int = main.progress.finish_level(0, 100.0)
	check(st == 3 and Profile.stars.get("0", 0) == 3, "3 yıldız kazanıldı")
	var tasks: Array = Profile.daily.get("tasks", [])
	check(tasks.size() == 3, "günün 3 görevi var")
	var t0: Dictionary = tasks[0]
	t0["progress"] = t0["need"]
	var gd := Profile.gold
	check(Progress.claim_daily(0) and Profile.gold == gd + int(t0["reward"]), "günlük görev ödülü alındı")
	check(not Progress.claim_daily(0), "ödül iki kez alınamıyor")
	check(main.ghost != null, "hayalet kaydı çalışıyor")

	# 25) Yeni hayvanlar, kapan, yay, avcı, kask
	p.place_at(Vector3(main.terrain.center_x(1500.0), 0, 1500.0))
	p.health.heal(100.0)
	await _wait(0.3)
	if p.mounted:
		p.toggle_mount()
	var base := p.physics.pos
	Profile.inventory[ItemDB.TRAP] = 2
	p.physics.heading = 0.0
	p.place_trap()
	check(get_tree().get_nodes_in_group("trap").size() >= 1, "kapan kuruldu")
	var trp: Trap = get_tree().get_nodes_in_group("trap")[-1]
	var victim: Animal = main.wildlife.spawn(Animal.Kind.BOAR, trp.global_position + Vector3(0, 0, 0.3))
	await _wait(0.3)
	check(victim.is_dead() and not trp.armed, "domuz kapana yakalandı")
	for k in [Animal.Kind.RABBIT, Animal.Kind.FOX, Animal.Kind.EAGLE]:
		var an: Animal = main.wildlife.spawn(k, base + Vector3(10, 0, 20))
		check(is_instance_valid(an) and an.hp >= 1, "%s oluşturuldu" % an.display_name())
	Profile.gold = 9000
	check(Profile.buy("weapon_bow") and Profile.weapon_model().get("ranged", false), "ok-yay alındı")
	var tgt: Animal = main.wildlife.spawn(Animal.Kind.WOLF, base + Vector3(0, 0, 15))
	tgt.state = "flee"
	tgt._stun = 99.0
	p.physics.heading = atan2(tgt.position.x - base.x, tgt.position.z - base.z)
	p._attack_cd = 0.0
	p.attack()
	await _wait(0.6)
	check(tgt.hp < 2, "ok kurda isabet etti (can %d)" % tgt.hp)
	var hn := Hunter.new()
	hn.setup(main.terrain, base + Vector3(0, main.terrain.height(base.x, base.z + 30) - base.y, 30), 5)
	main.wildlife.add_child(hn)
	hn.died.connect(main.wildlife._on_hunter_died)
	main.wildlife.hunters.append(hn)
	var hp_h: float = p.health.current
	await _wait(6.0)
	check(hn.state != "idle" or p.health.current < hp_h, "avcı nişan aldı / ateş etti")
	var gh := Profile.gold
	hn.take_hit(3)
	check(hn.is_dead() and Profile.gold == gh + 80, "avcı yenildi (+80)")
	Profile.buy("helmet_pro")
	check(Profile.helmet_model()["crash"] < 0.5, "pro kask takıldı")
	p.toggle_mount()

	# 26) Yeti boss: kapanla sersemlet, vur
	var yb := Yeti.new()
	yb.boss = true
	main.add_child(yb)
	yb.setup(main.terrain, p, base + Vector3(0, 0, -10))
	var tr2 := Trap.new()
	main.add_child(tr2)
	tr2.global_position = yb.position
	yb.active = true
	await _wait(0.2)
	check(yb.is_stunned() and yb.hp == 5, "Yeti kapana kısıldı (can %d)" % yb.hp)
	for i in 5:
		yb._stun = 2.0
		yb.take_hit()
	check(yb.defeated, "Yeti boss yenildi")
	yb.queue_free()

	# 27) Kozmetik, ayarlar, müzik, mağara
	Profile.gold = 1000
	check(Profile.buy_cosmetic("jacket", 2) and p._jacket_mat.albedo_color.is_equal_approx(Profile.COSMETIC_COLORS["jacket"][2]), "mont rengi değişti")
	check(Profile.has_cosmetic("jacket", 2) and Profile.gold == 940, "kozmetik satın alındı (60)")
	Profile.graphics = 0
	main._apply_graphics()
	check(not main._sun.shadow_enabled and World.TERRAIN_VIEW < 400.0, "düşük grafik: gölge kapalı, kısa görüş")
	Profile.graphics = 1
	main._apply_graphics()
	Profile.tilt = true
	check(is_equal_approx(p.tilt_steer(), 0.0), "eğme: masaüstünde etkisiz")
	Profile.tilt = false
	Sfx.set_music("chase")
	check(Sfx._music_want == "chase" and Sfx._music[1].stream != null, "takip müziği seçildi")
	Sfx.set_music("calm")
	var gc := Profile.gold
	var cv: Vector3 = main.terrain.caves[0]
	if p.mounted:
		pass
	p.place_at(Vector3(cv.x - cv.z * 2.0, 0, cv.y))
	await _wait(0.5)
	if p.mounted:
		p.toggle_mount()
	p.energy.current = 20.0
	await _wait(1.5)
	check(p.rest_state() == "cave", "mağarada dinleniyor")
	check(Profile.gold >= gc + 75, "mağara hazinesi alındı")
	check(p.energy.current > 23.0, "mağarada enerji doldu")

	# 28) Seviye, güçlendirme, görevler
	Profile.xp_enabled = true
	Profile.level = 1
	Profile.xp = 0
	var g7 := Profile.gold
	Profile.add_xp(Profile.xp_needed())
	check(Profile.level == 2 and Profile.gold == g7 + 40, "seviye atladı, ödül verildi")
	Profile.add_xp(100000)
	check(Profile.level == Profile.MAX_LEVEL and Profile.xp == 0, "en fazla 20. seviye")
	check(is_equal_approx(Profile.bonus_health(), 95.0) and Profile.bonus_damage() == 4, "20. seviye: +95 can, +4 saldırı")
	check(Profile.jump_mult() > 1.25 and Profile.fall_resist() < 0.65, "zıplama arttı, düşme hasarı azaldı")
	Profile.level = 1
	Profile.xp = 0
	Profile.add_xp(100000)
	await _wait(0.2)
	check(p.health.max_health >= 195.0, "20. seviyede can 195")
	check(p.attack_damage(1) >= 5, "seviyeyle saldırı arttı")
	Profile.level = 1
	Profile.xp = 0
	Profile.mark_changed()
	await _wait(0.2)
	var jb7 := p.physics.jump_speed
	p.add_buff("jump")
	check(p.physics.jump_speed > jb7 * 1.15, "zıplama güçlendirmesi")
	p.add_buff("shield")
	var hp07 := p.health.current
	p.health.damage(20.0, "animal")
	check(is_equal_approx(p.health.current, hp07), "kalkan hasarı engelledi")
	p.add_buff("speed")
	check(p.buff_text().contains("HIZ"), "HUD güçlendirme yazısı")
	p.buffs = {"speed": 0.05, "jump": 0.05, "shield": 0.05}
	await _wait(0.3)
	check(p.buffs.is_empty() and is_equal_approx(p.physics.jump_speed, jb7) and not p.health.shield, "güçlendirmeler bitti")
	check(main.pickups.buffs_remaining() > 3, "yolda güçlendirmeler var")
	main.quests.accept({"id": "boar", "text": "x", "need": 2, "reward": 140, "progress": 0})
	EventBus.animal_killed.emit("Yaban domuzu", 10)
	EventBus.trick_landed.emit("Öne takla")
	check(int(main.quests.active["progress"]) == 1, "domuz görevi ilerledi")
	main.quests.active = {}

	# 29) Yetenek, kombo, köpek, olaylar, boss9, zor mod, yedek kodu
	Profile.level = 6
	Profile.skills = {"hunter": 0, "endurance": 0, "speed": 0, "acrobat": 0}
	check(Profile.skill_points() == 5, "5 yetenek puanı")
	check(Profile.add_skill("endurance") and Profile.add_skill("hunter") and Profile.add_skill("hunter"), "yetenek alındı")
	await _wait(0.2)
	check(Profile.bonus_damage() >= 2 and p.health.max_health >= 100.0 + 25.0 + 6.0 - 0.1, "yetenek etkisi: saldırı ve can")
	var gk9 := Profile.gold
	p._reward_jump(3.2, 15.0, 0, 0, false)
	var plain9 := Profile.gold - gk9
	gk9 = Profile.gold
	p.chain = 0
	p._t_since_trick = 99.0
	p._reward_jump(3.2, 15.0, 2, 1, true)
	check(Profile.gold - gk9 > plain9 * 3, "süper kombo daha çok altın")
	var dg9 := Dog.new()
	main.add_child(dg9)
	dg9.setup(main.terrain, p, main.wildlife)
	var wv9: Animal = main.wildlife.spawn(Animal.Kind.WOLF, p.physics.pos + Vector3(2.0, 0, 2.0))
	wv9.state = "chase"
	await _wait(3.0)
	check(dg9.warnings >= 1, "köpek havladı")
	dg9._fetch()
	check(dg9.fetched == 1, "köpek eşya buldu")
	dg9.queue_free()
	var nb9: int = main.wildlife.animals.size()
	main.events.trigger("wolves")
	check(main.wildlife.animals.size() == nb9 + 3, "olay: kurt baskını")
	var g39 := Profile.gold
	main.events.trigger("treasure")
	check(Profile.gold > g39, "olay: hazine")
	main.events.trigger("fog")
	check(main.day_night.event_fog > 0.0, "olay: sis")
	var obs09: int = main.world.obstacles_near(p.physics.pos.z + 70.0).size()
	main.events.trigger("rockfall")
	await _wait(1.5)
	check(main.world.obstacles_near(p.physics.pos.z + 70.0).size() > obs09, "olay: kaya düştü")
	var boss9: Animal = main.wildlife.spawn(Animal.Kind.BEAR, p.physics.pos + Vector3(30, 0, 30))
	boss9.make_boss("DEV AYI", 1.8, 4)
	check(boss9.hp == 24 and boss9.gold_value() == 600, "dev ayı: 24 can, 600 altın")
	while not boss9.is_dead():
		boss9.take_hit(5, p.physics.pos)
	await _wait(0.2)
	check(Profile.achievements.get("boss", false), "boss9 başarımı")
	Profile.hard = true
	var gh9 := Profile.gold
	Profile.add_gold(10)
	check(Profile.gold == gh9 + 20, "zor mod: iki kat altın")
	Profile.hard = false
	Profile.gold = 777
	var code9 := Profile.export_code()
	Profile.gold = 1
	check(Profile.import_code(code9) and Profile.gold == 777, "yedek kodu geri yüklendi")
	check(not Profile.import_code("çöp"), "bozuk kod reddedildi")

	print("SENARYO: %d hata" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
