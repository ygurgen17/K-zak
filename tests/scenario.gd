extends Node
## Senaryo testi: dur, in, ateş yak, ye, bin, eşya topla.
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

	# 2) Fren ile dur, ağaçtan uzakta ateş yakılamaz
	Input.action_press("brake")
	await _wait(4.0)
	Input.action_release("brake")
	check(p.physics.speed() < Player.DISMOUNT_MAX_SPEED, "frenle durdu (%.1f m/s)" % p.physics.speed())
	check(p.can_dismount(), "durunca inilebilir")

	# 3) Bir ağacın dibine ışınla, in, ateş yak
	var tree := Vector2.ZERO
	var ci: int = main.world.chunk_index(400.0)
	tree = main.world._trees[ci][0]
	var spot := Vector3(tree.x + 2.5, 0, tree.y)
	spot.y = main.terrain.height(spot.x, spot.z)
	p.physics.reset(spot, 0.0)
	p._last_pos = spot
	await _wait(0.3)
	p.toggle_mount()
	check(not p.mounted, "tahtadan indi")
	p.use_item(ItemDB.LIGHTER)
	check(_msgs[-1] == "Çakmağın yok", "çakmak yokken ateş yakılamıyor")
	p.inventory.add(ItemDB.LIGHTER)
	p.health.damage(50.0, "test")
	p.energy.drain(60.0)
	var hp0: float = p.health.current
	var en0: float = p.energy.current
	p.use_item(ItemDB.LIGHTER)
	check(get_tree().get_nodes_in_group("campfire").size() == 1, "ateş yandı")
	check(p.inventory.count(ItemDB.LIGHTER) == 0, "çakmak harcandı")
	await _wait(5.0)
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots + "/fire.png")
	check(p.health.current > hp0 + 10.0, "ateş başında can doldu (%.0f → %.0f)" % [hp0, p.health.current])
	check(p.energy.current > en0 + 20.0, "ateş başında enerji doldu (%.0f → %.0f)" % [en0, p.energy.current])

	# 4) Yemek ye
	var en1: float = p.energy.current
	p.use_item(ItemDB.FOOD)
	check(p.energy.current > en1, "yemek enerji verdi")
	check(p.inventory.count(ItemDB.FOOD) == 0, "yemek envanterden düştü")

	# 5) Tekrar bin, gaz ver, kay ve eşya topla
	p.toggle_mount()
	check(p.mounted, "tahtaya bindi")
	var e2: float = p.energy.current
	Input.action_press("accelerate")
	await _wait(2.0)
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots + "/gas.png")
	Input.action_release("accelerate")
	check(p.energy.current < e2, "kaymak ve gaz enerji harcıyor")

	# Eşyaya ışınlan, topla
	var items: Array = main.pickups._items
	var it: Node3D = items[0]["node"]
	var before: int = main.pickups.remaining()
	p.physics.reset(Vector3(it.position.x, main.terrain.height(it.position.x, it.position.z - 6.0), it.position.z - 6.0), 0.0)
	p.physics.vel = Vector3(0, 0, 8)
	await _wait(1.5)
	check(main.pickups.remaining() == before - 1 and _picked >= 1, "üzerinden geçince eşya toplandı")

	# 6) Kurt: dururken saldırır, ateşten kaçar
	Input.action_press("brake")
	await _wait(4.0)
	Input.action_release("brake")
	p.toggle_mount()
	check(not p.mounted, "mola için indi")
	p.health.heal(100.0)
	var pp := p.physics.pos
	var wolf: Animal = main.wildlife.spawn(Animal.Kind.WOLF, pp + Vector3(12, 0, 4))
	var hp_w: float = p.health.current
	await _wait(4.0)
	check(p.health.current < hp_w, "kurt yetişip saldırdı (%.0f → %.0f)" % [hp_w, p.health.current])
	check(_msgs.has("Kurt saldırdı! -7 can"), "saldırı bildirimi gösterildi")
	var fire := Campfire.new()
	main.add_child(fire)
	fire.global_position = pp + Vector3(0, 0, 1.5)
	await _wait(1.0)
	var hp_f: float = p.health.current
	await _wait(3.0)
	check(wolf.state == "flee" or wolf.state == "return", "kurt ateşten kaçıyor (%s)" % wolf.state)
	check(p.health.current >= hp_f, "ateş başında saldırı yok")
	check(main.wildlife.animals.size() > 5, "pistte hayvanlar var (%d)" % main.wildlife.animals.size())

	print("SENARYO: %d hata" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
