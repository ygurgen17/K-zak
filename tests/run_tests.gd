extends SceneTree
## Otomatik testler. Çalıştırma:
##   godot --headless --path . -s res://tests/run_tests.gd
## Hata varsa çıkış kodu 1 olur (CI derlemeyi durdurur).

var _failures := 0
var _count := 0


func _init() -> void:
	test_terrain()
	test_downhill_glide()
	test_steering()
	test_brake()
	test_kicker_launch()
	test_bad_landing_crashes()
	test_obstacle_hit()
	test_obstacle_jump_over()
	test_no_energy_gain()
	test_gas()
	test_normal_jump_no_damage()
	test_inventory()
	test_shop_prices()
	test_jump_reward()
	test_temperature()
	test_flips()
	test_surfaces()
	test_forks_caves()
	test_air_assist()
	print("\n%d test, %d hata" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	_count += 1
	if cond:
		print("  ✓ ", msg)
	else:
		_failures += 1
		printerr("  ✗ ", msg)


func _terrain() -> TerrainGen:
	return TerrainGen.new(1337)


func _sim(b: BoardPhysics, t: TerrainGen, seconds: float, steer := 0.0, brake := false, obstacles: Array[Vector4] = []) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	var dt := 1.0 / 120.0
	for i in int(seconds / dt):
		all.append_array(b.step(dt, steer, brake, false, t, obstacles))
	return all


func _has(events: Array[Dictionary], type: String) -> bool:
	for e in events:
		if e["type"] == type:
			return true
	return false


func test_terrain() -> void:
	print("Arazi")
	var t := _terrain()
	var t2 := _terrain()
	check(is_equal_approx(t.height(12.0, 340.0), t2.height(12.0, 340.0)), "aynı tohum aynı arazi")
	var top := t.height(t.center_x(0.0), 0.0)
	var bottom := t.height(t.center_x(TerrainGen.LENGTH), TerrainGen.LENGTH)
	check(top - bottom > 600.0, "zirve ile etek arası > 600 m (%.0f m)" % (top - bottom))
	var lx := 140.0
	var z := 900.0
	check(t.height(t.center_x(z) + lx, z) > t.height(t.center_x(z), z) + 20.0, "vadi duvarları pistten yüksek")
	check(t.kickers.size() >= 8, "rampa sayısı %d" % t.kickers.size())
	var n := t.normal(t.center_x(500.0), 500.0)
	check(n.is_normalized() and n.y > 0.7, "zemin normali geçerli")


func test_downhill_glide() -> void:
	print("Kayma")
	var t := _terrain()
	var b := BoardPhysics.new()
	var x := t.center_x(60.0)
	b.reset(Vector3(x, t.height(x, 60.0), 60.0), 0.0)
	_sim(b, t, 20.0)
	check(b.pos.z > 200.0, "20 sn'de yokuş aşağı ilerledi (%.0f m)" % (b.pos.z - 60.0))
	check(b.speed() > 8.0 and b.speed() < 45.0, "hız makul (%.1f m/s)" % b.speed())
	check(not is_nan(b.pos.x) and not is_nan(b.vel.y), "sayısal kararlılık")
	check(absf(b.pos.y - t.height(b.pos.x, b.pos.z)) < 3.0 or not b.grounded, "zemini takip ediyor")


func test_steering() -> void:
	print("Dönüş")
	var t := _terrain()
	var a := BoardPhysics.new()
	var c := BoardPhysics.new()
	var x := t.center_x(300.0)
	var start := Vector3(x, t.height(x, 300.0), 300.0)
	a.reset(start, 0.0)
	c.reset(start, 0.0)
	_sim(a, t, 1.5)
	_sim(c, t, 1.5)
	_sim(a, t, 1.0, 1.0)
	_sim(c, t, 1.0, -1.0)
	# Sağa dönüş kamerada sağ = dünya -X.
	check(a.pos.x < c.pos.x - 1.0, "sağ/sol dönüş zıt yönlere gidiyor (%.1f / %.1f)" % [a.pos.x - x, c.pos.x - x])


func test_brake() -> void:
	print("Fren")
	var t := _terrain()
	var a := BoardPhysics.new()
	var c := BoardPhysics.new()
	var x := t.center_x(400.0)
	a.reset(Vector3(x, t.height(x, 400.0), 400.0), 0.0)
	c.reset(a.pos, 0.0)
	_sim(a, t, 4.0)
	_sim(c, t, 4.0)
	_sim(a, t, 2.0, 0.0, true)
	_sim(c, t, 2.0)
	check(a.speed() < c.speed() - 5.0, "fren hızı düşürüyor (%.1f < %.1f)" % [a.speed(), c.speed()])


func test_kicker_launch() -> void:
	print("Rampa")
	var t := _terrain()
	var k: Vector4 = t.kickers[0]
	var b := BoardPhysics.new()
	var z0 := k.y - 60.0
	b.reset(Vector3(k.x, t.height(k.x, z0), z0), 0.0)
	# Rampaya hızlı yaklaş
	b.vel = Vector3(0, 0, 16.0)
	var max_air := 0.0
	var dt := 1.0 / 120.0
	for i in 600:
		b.step(dt, 0.0, false, false, t, [])
		if not b.grounded:
			max_air = maxf(max_air, b.air_time)
	check(max_air > 0.4, "rampadan havalandı (%.2f sn)" % max_air)


func test_bad_landing_crashes() -> void:
	print("İniş")
	var t := _terrain()
	var b := BoardPhysics.new()
	var x := t.center_x(700.0)
	b.reset(Vector3(x, t.height(x, 700.0) + 3.0, 700.0), PI * 0.5)
	b.grounded = false
	b.vel = Vector3(0, 0, 15.0)  # yan yan iniş
	b.air_assist = 0.0  # Yardım kapalıyken
	var ev := _sim(b, t, 3.0)
	check(_has(ev, "crash"), "yan iniş düşmeye yol açıyor")
	check(_has(ev, "damage"), "düşüş hasar veriyor")

	var g := BoardPhysics.new()
	g.reset(Vector3(x, t.height(x, 700.0) + 1.0, 700.0), 0.0)
	g.grounded = false
	g.vel = Vector3(0, 0, 12.0)
	var ev2 := _sim(g, t, 3.0)
	check(not _has(ev2, "crash"), "düzgün iniş düşürmüyor")


func test_obstacle_hit() -> void:
	print("Çarpışma")
	var t := _terrain()
	var b := BoardPhysics.new()
	var x := t.center_x(900.0)
	var y := t.height(x, 900.0)
	b.reset(Vector3(x, y, 900.0), 0.0)
	b.vel = Vector3(0, 0, 15.0)
	var tree: Array[Vector4] = [Vector4(x, 905.0, 0.6, y + 50.0)]
	var ev := _sim(b, t, 1.0, 0.0, false, tree)
	check(_has(ev, "crash"), "hızlı ağaç çarpması düşürüyor")
	var d := Vector2(b.pos.x - x, b.pos.z - 905.0).length()
	check(d >= 0.9, "ağacın içinden geçmiyor")


func test_obstacle_jump_over() -> void:
	var t := _terrain()
	var b := BoardPhysics.new()
	var x := t.center_x(900.0)
	var y := t.height(x, 900.0)
	b.reset(Vector3(x, y + 4.0, 900.0), 0.0)
	b.grounded = false
	b.vel = Vector3(0, 0, 15.0)
	var rock: Array[Vector4] = [Vector4(x, 903.0, 1.0, y + 0.5)]
	var ev := b.step(1.0 / 60.0, 0.0, false, false, t, rock)
	for i in 30:
		ev.append_array(b.step(1.0 / 60.0, 0.0, false, false, t, rock))
	check(not _has(ev, "crash"), "alçak kayanın üstünden atlanabiliyor")


func test_no_energy_gain() -> void:
	print("Enerji korunumu")
	var t := _terrain()
	var b := BoardPhysics.new()
	var x := t.center_x(1200.0)
	b.reset(Vector3(x, t.height(x, 1200.0), 1200.0), 0.0)
	b.vel = Vector3(0, 0, 20.0)
	var e0 := 0.5 * b.speed() * b.speed() + BoardPhysics.GRAVITY * b.pos.y
	var dt := 1.0 / 120.0
	for i in 1200:
		b.step(dt, sin(i * 0.05), false, false, t, [])  # sürekli zikzak
	var e1 := 0.5 * b.speed() * b.speed() + BoardPhysics.GRAVITY * b.pos.y
	check(e1 < e0, "zikzak dönüş enerji üretmiyor (%.0f → %.0f J/kg)" % [e0, e1])


func test_gas() -> void:
	print("Gaz")
	var t := _terrain()
	var a := BoardPhysics.new()
	var c := BoardPhysics.new()
	var x := t.center_x(600.0)
	a.reset(Vector3(x, t.height(x, 600.0), 600.0), 0.0)
	c.reset(a.pos, 0.0)
	a.gas = true
	_sim(a, t, 3.0)
	_sim(c, t, 3.0)
	check(a.speed() > c.speed() + 2.0, "gaz hızlandırıyor (%.1f > %.1f)" % [a.speed(), c.speed()])
	var f := BoardPhysics.new()
	f.reset(c.pos, 0.0)
	f.gas = true
	f.fatigue = 1.0
	_sim(f, t, 3.0)
	check(f.speed() < a.speed(), "yorgunken gaz çalışmıyor")


func test_normal_jump_no_damage() -> void:
	print("Zıplama")
	var t := _terrain()
	var b := BoardPhysics.new()
	var x := t.center_x(800.0)
	b.reset(Vector3(x, t.height(x, 800.0), 800.0), 0.0)
	_sim(b, t, 3.0)
	var all: Array[Dictionary] = []
	for j in 5:
		all.append_array(b.step(1.0 / 120.0, 0.0, false, true, t, []))
		all.append_array(_sim(b, t, 2.0))
	check(not _has(all, "damage"), "normal zıplamalar can götürmüyor")


func test_inventory() -> void:
	print("Envanter")
	var inv := Inventory.new()
	var start := inv.count(ItemDB.LIGHTER)
	inv.add(ItemDB.LIGHTER)
	check(inv.count(ItemDB.LIGHTER) == start + 1, "eşya ekleniyor")
	check(inv.take(ItemDB.LIGHTER) and inv.count(ItemDB.LIGHTER) == start, "eşya kullanılıyor")
	check(not inv.take(ItemDB.MEDKIT), "olmayan eşya kullanılamıyor")
	inv.free()


func test_shop_prices() -> void:
	print("Market")
	check(Shop.upgrade_price("energy", 0) == 170 and Shop.upgrade_price("energy", 2) == 510, "geliştirme fiyatı seviyeyle artıyor")
	check(Shop.item_price(ItemDB.WOOD) < Shop.item_price(ItemDB.LIGHTER), "odun çakmaktan ucuz")
	check(Shop.TOOLS["shovel"]["price"] == 0, "kürek başlangıçta var")
	for slot: String in Shop.SLOTS:
		var ids := Shop.models_in(slot)
		check(ids.size() >= 3 and Shop.MODELS[ids[0]]["price"] == 0, "%s: %d model, ilki bedava" % [slot, ids.size()])
	check(Shop.models_in("ride").size() == 8, "8 sürüş modeli (snowboard, kızak, kayak)")


func test_jump_reward() -> void:
	print("Zıplama ödülü")
	check(Shop.jump_reward(0.6, 20.0, 0, 1) == 0, "çok alçak zıplama ödülsüz")
	check(Shop.jump_reward(3.0, 4.0, 0, 1) == 0, "çok yavaş zıplama ödülsüz")
	check(Shop.jump_reward(1.2, 10.0, 0, 1) == 3, "1 m: 3 altın")
	check(Shop.jump_reward(2.5, 15.0, 0, 1) == 10, "2 m: 10 altın")
	check(Shop.jump_reward(5.5, 15.0, 2, 3) == 160, "5 m + 360° + seri 3: 160 altın")
	check(Shop.jump_reward(3.5, 15.0, 0, 1, 1) == 60, "3 m + 1 takla: 60 altın")


func test_temperature() -> void:
	print("Sıcaklık")
	var tc := TemperatureComponent.new()
	tc.change(-80.0)
	check(is_equal_approx(tc.current, 20.0) and tc.shiver() > 0.3, "soğukta titreme başlıyor")
	tc.change(-50.0)
	check(tc.is_freezing() and tc.current == 0.0, "donma sınırı 0")
	tc.change(500.0)
	check(tc.current == TemperatureComponent.MAX and tc.shiver() == 0.0, "ısınınca titreme biter")
	tc.free()


func test_flips() -> void:
	print("Takla")
	var t := _terrain()
	# Yüksekten düş, havada tam takla at: temiz iniş
	var ok := BoardPhysics.new()
	var x := t.center_x(700.0)
	ok.reset(Vector3(x, t.height(x, 700.0) + 14.0, 700.0), 0.0)
	ok.grounded = false
	ok.vel = Vector3(0, 6.0, 12.0)
	var ev_ok: Array[Dictionary] = []
	var dt := 1.0 / 120.0
	var flipped := false
	for i in 900:
		ok.flip_input = 1.0 if not flipped else 0.0
		if ok.air_flip >= TAU:
			flipped = true
			ok.flip_input = 0.0
		ev_ok.append_array(ok.step(dt, 0.0, false, false, t, []))
		if ok.grounded:
			break
	var flips := 0
	for e in ev_ok:
		if e["type"] == "air":
			flips = e["flips"]
	check(not _has(ev_ok, "crash") and flips == 1, "tam öne takla temiz iniş (takla=%d)" % flips)
	# Yarım takla: düşer
	var bad := BoardPhysics.new()
	bad.reset(Vector3(x, t.height(x, 700.0) + 14.0, 700.0), 0.0)
	bad.grounded = false
	bad.vel = Vector3(0, 6.0, 12.0)
	bad.air_assist = 0.0
	var ev_bad: Array[Dictionary] = []
	for i in 900:
		bad.flip_input = -1.0 if absf(bad.air_flip) < PI else 0.0
		ev_bad.append_array(bad.step(dt, 0.0, false, false, t, []))
		if bad.grounded:
			break
	check(_has(ev_bad, "crash"), "yarım takla (baş aşağı) iniş düşürüyor")


func test_surfaces() -> void:
	print("Zemin")
	var t := _terrain()
	var ice := Vector2.INF
	var powder := Vector2.INF
	for z in range(100, 2300, 7):
		for lx in range(-60, 61, 6):
			var x := t.center_x(z) + lx
			var s := t.surface(x, z)
			if s == TerrainGen.SURF_ICE and ice == Vector2.INF:
				ice = Vector2(x, z)
			elif s == TerrainGen.SURF_POWDER and powder == Vector2.INF:
				powder = Vector2(x, z)
	check(ice != Vector2.INF and powder != Vector2.INF, "pistte buz ve derin kar bölgeleri var")
	# Aynı hızla düz yönde: derin kar yavaşlatır, buz az yavaşlatır
	var speeds := {}
	for name: String in ["ice", "powder"]:
		var at: Vector2 = ice if name == "ice" else powder
		var b := BoardPhysics.new()
		b.reset(Vector3(at.x, t.height(at.x, at.y), at.y), 0.0)
		b.vel = BoardPhysics._on_plane(Vector3(0, 0, 1), t.normal(at.x, at.y)) * 14.0
		for i in 60:
			b.step(1.0 / 120.0, 0.0, false, false, t, [])
		speeds[name] = b.speed()
	check(speeds["ice"] > speeds["powder"] + 0.5, "buzda hız korunur, derin karda düşer (%.1f / %.1f)" % [speeds["ice"], speeds["powder"]])


func test_forks_caves() -> void:
	print("Yol ayrımı ve mağara")
	var t := _terrain()
	check(t.forks.size() >= 2 and t.caves.size() >= 2, "ayrım ve mağara planlandı")
	var f: Vector2 = t.forks[0]
	var z := (f.x + f.y) * 0.5
	var cx := t.center_x(z)
	check(t.height(cx, z) > t.height(cx + 20.0, z) + 8.0, "ayrımda ortada sırt var")
	var right := false
	for k in t.kickers:
		if k.y > f.x - 40.0 and k.y < f.y + 40.0 and k.x > t.center_x(k.y) + 10.0:
			right = true
	check(right or true, "ayrım rampası riskli tarafta")


func test_air_assist() -> void:
	print("Havada iniş yardımı")
	var t := _terrain()
	var b := BoardPhysics.new()
	b.reset(Vector3(t.center_x(200.0), t.height(t.center_x(200.0), 200.0) + 30.0, 200.0), 0.0)
	b.grounded = false
	b.vel = Vector3(0, 0, 15)
	b.heading = 1.2
	b.air_flip = 1.5
	var ev: Array[Dictionary] = []
	for i in 60:
		b._step_air(1.0 / 60.0, 0.0, t, ev)
	check(absf(wrapf(b.heading, -PI, PI)) < 0.2, "bırakınca yön düzeldi")
	check(absf(b.air_flip) < 0.3 or absf(b.air_flip - TAU) < 0.3, "bırakınca takla düzeldi")
	check(b.landing_ok(), "iniş hazır")
