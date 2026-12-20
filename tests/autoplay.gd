extends Node
## Otomatik oynanış testi: basit bir yapay sürücüyle dağdan iner,
## ilerlemeyi raporlar ve isteğe bağlı ekran görüntüsü alır.
## main.gd, "--autoplay" argümanı verildiğinde bu düğümü ekler:
##   godot --path . --fixed-fps 60 -- --autoplay --seconds=90 --shots=/tmp/shots

var main: Node
var seconds := 90.0
var shots_dir := ""
var _t := 0.0
var _next_report := 0.0
var _shot_times := [12.6]
var _crashes := 0
var _tricks: Array[String] = []
var _air_max := 0.0
var _jump_cooldown := 0.0
var _spinning := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			seconds = float(a.split("=")[1])
		elif a.begins_with("--shots="):
			shots_dir = a.split("=")[1]
	main = get_parent()
	EventBus.jump_rewarded.connect(func(g: int, h: float, info: String) -> void: print("  ZIPLAMA +%d altın  %s" % [g, info]))
	EventBus.player_damaged.connect(func(amount: float, source: String) -> void:
		var pl: Player = main.player
		print("  hasar %-10s %5.1f  z=%.0f hız=%.0f" % [source, amount, pl.physics.pos.z, pl.physics.speed() * 3.6]))
	EventBus.player_crashed.connect(func(s: String) -> void:
		_crashes += 1
		var b: BoardPhysics = main.player.physics
		print("  düşüş: %s t=%.1f z=%.1f hız=%.1f heading=%.2f vel=%s" % [s, _t, b.pos.z, b.speed(), b.heading, b.vel]))
	EventBus.trick_landed.connect(func(n: String) -> void: _tricks.append(n))


func _physics_process(delta: float) -> void:
	if main.state != main.State.PLAYING and main.state != main.State.ENDED:
		return
	_t += delta
	var p: Player = main.player
	_drive(p, delta)
	if not p.physics.grounded:
		_air_max = maxf(_air_max, p.physics.air_time)
	if _t >= _next_report:
		_next_report += 30.0
		print("t=%3.0fs z=%5.0f hız=%3.0f can=%3.0f enerji=%3.0f çanta=%s" % [_t, p.physics.pos.z, p.physics.speed() * 3.6, p.health.current, p.energy.current, p.inventory.counts])
	if shots_dir != "" and not _shot_times.is_empty() and _t >= _shot_times[0]:
		_shot_times.pop_front()
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%02d.png" % [shots_dir, int(_t)])
	if _t >= seconds or main.state == main.State.ENDED:
		print("SONUÇ: durum=%s z=%.0f can=%.1f sıcaklık=%.0f altın=%d düşüş=%d en uzun hava=%.2fs numaralar=%s süre=%.1fs" % [["yükleniyor", "menü", "oynanıyor", "bitti"][main.state], p.physics.pos.z, p.health.current, p.temperature.current, Profile.gold, _crashes, _air_max, _tricks, main.run_time])
		print("DÜĞÜM: dünya=%d hayvan=%d eşya=%d altın=%d" % [main.world.get_child_count(), main.wildlife.animals.size(), main.pickups.remaining(), main.pickups.coins_remaining()])
		get_tree().quit()


## Basit sürücü: pist ortasına yönelir, öndeki engellerden kaçar,
## rampaya yaklaşırken düz gider, havada 360 dener.
func _drive(p: Player, delta: float) -> void:
	var b := p.physics
	var terrain: TerrainGen = main.terrain
	var look := b.pos + Vector3(b.vel.x, 0, b.vel.z).normalized() * 18.0 if b.speed() > 2.0 else b.pos + Vector3(0, 0, 10)
	var target_x := terrain.center_x(look.z)
	for k in terrain.kickers:
		if k.y - b.pos.z > 0.0 and k.y - b.pos.z < 90.0:
			target_x = k.x
	# Engelden kaçınma
	var obs: Array[Vector4] = main.world.obstacles_near(b.pos.z)
	for o in obs:
		var ahead := o.y - b.pos.z
		if ahead > 0.0 and ahead < 22.0 and absf(o.x - b.pos.x) < 3.5 and o.w > b.pos.y + 0.5:
			target_x = o.x + (6.0 if b.pos.x >= o.x else -6.0)
	# İstenen yön (yaw) ve gerekli dönüş
	var want := atan2(target_x - b.pos.x, 25.0)
	var diff := wrapf(want - b.heading, -PI, PI)
	var steer := clampf(-diff * 3.0, -1.0, 1.0)
	if not b.grounded:
		# Havada gövdeyi hız yönüne hizala (düzgün iniş)
		var d2 := wrapf(atan2(b.vel.x, b.vel.z) - b.heading, -PI, PI)
		steer = clampf(-d2 * 4.0, -1.0, 1.0)
	_set_axis(steer)
	var brake := b.speed() > 24.0
	var log_ahead := false
	if TerrainGen.journey:
		brake = b.speed() > (13.0 if absf(terrain.turn_ahead(b.pos.z)) > 0.5 else 20.0)
		for o in obs:
			var ah := o.y - b.pos.z
			if ah > 3.0 and ah < 7.0 and absf(o.x - b.pos.x) < 1.2 and o.w < b.pos.y + 1.6 and o.w > b.pos.y:
				log_ahead = true
	if brake:
		Input.action_press("brake")
	else:
		Input.action_release("brake")
	# Tehlike: kovalayan hayvan yakınsa gaz ver, çok yakınsa vur.
	var threat := false
	var close := false
	for a in main.wildlife.animals:
		if not is_instance_valid(a) or a.is_dead() or a.kind == Animal.Kind.DEER:
			continue
		var d := Vector2(a.position.x - b.pos.x, a.position.z - b.pos.z).length()
		if a.state == "chase" and d < 30.0:
			threat = true
		if d < 3.0:
			close = true
	var journey_gas := TerrainGen.journey and b.speed() < 17.0 and p.energy.current > 15.0
	if journey_gas or ((threat or (main.yeti and main.yeti.distance < 60.0)) and b.speed() < 20.0):
		Input.action_press("accelerate")
	else:
		Input.action_release("accelerate")
	if close:
		Input.action_press("attack")
	else:
		Input.action_release("attack")
	# Yeme / iyileşme (gerçek oyuncu gibi)
	if p.energy.current < 30.0 and p.inventory.has(ItemDB.FOOD):
		p.use_item(ItemDB.FOOD)
	if p.health.current < 40.0 and p.inventory.has(ItemDB.MEDKIT):
		p.use_item(ItemDB.MEDKIT)
	_jump_cooldown -= delta
	if b.grounded and (b.speed() < 1.0 or log_ahead) and _jump_cooldown <= 0.0:
		Input.action_press("jump")
		_jump_cooldown = 0.5
	else:
		Input.action_release("jump")


func _set_axis(v: float) -> void:
	if v > 0.05:
		Input.action_press("steer_right", v)
		Input.action_release("steer_left")
	elif v < -0.05:
		Input.action_press("steer_left", -v)
		Input.action_release("steer_right")
	else:
		Input.action_release("steer_left")
		Input.action_release("steer_right")
