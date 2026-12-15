extends Node
## Yeti bölümü testi: godot --path . --fixed-fps 60 -- --yetitest --level=3

var main: Node
var _fails := 0


func _ready() -> void:
	main = get_parent()
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	print(("  ✓ " if cond else "  ✗ ") + msg)
	if not cond:
		_fails += 1


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, true).timeout


func _run() -> void:
	var p: Player = main.player
	var y: Yeti = main.yeti
	check(y != null and y.active, "Yeti aktif")
	var d0: float = y.distance
	# Gaz verip kaç: mesafe korunmalı
	Input.action_press("accelerate")
	await _wait(8.0)
	Input.action_release("accelerate")
	check(y.distance > 20.0, "hızlı kayarken Yeti yetişemiyor (%.0f m)" % y.distance)
	# Dur: Yeti yakalar
	p.place_at(Vector3(main.terrain.center_x(500.0), 0, 500.0))
	y.position = Vector3(p.physics.pos.x, 0, p.physics.pos.z - 40.0)
	p.controls_enabled = false
	p.auto_brake = true
	var hp: float = p.health.current
	await _wait(6.0)
	check(p.health.current <= hp - Yeti.CATCH_DAMAGE + 0.1, "durunca Yeti yakaladı (-%d can)" % int(hp - p.health.current))
	check(y.distance > 10.0, "yakaladıktan sonra geri çekildi (%.0f m)" % y.distance)
	# Kulübede güvende
	p.controls_enabled = true
	p.auto_brake = false
	p.health.heal(100.0)
	var cabin: Cabin = main.world.cabins[0]
	p.place_at(cabin.spawn_point())
	await _wait(0.3)
	p.toggle_mount()
	y.position = cabin.global_position + Vector3(0, 0, -60)
	var hp2: float = p.health.current
	await _wait(8.0)
	check(p.health.current >= hp2 and y.distance >= Yeti.SAFE_KEEP - 2.0, "kulübede Yeti yaklaşmıyor (%.0f m)" % y.distance)
	p.attack()
	await _wait(0.2)
	check(main.wildlife.animals.size() > 0, "pusu kurtları yerleşti (%d hayvan)" % main.wildlife.animals.size())
	var ambushers := 0
	for a in main.wildlife.animals:
		if a.ambush:
			ambushers += 1
	check(ambushers >= 8, "pusu kurdu sayısı %d" % ambushers)
	print("YETİ: %d hata" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
