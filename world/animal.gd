class_name Animal
extends Node3D
## Vahşi hayvan (kurt / ayı).
## Boşta dolaşır; oyuncu yaklaşınca kovalar, yetişirse saldırır.
## Ateşten korkar: yakında ateş varsa kaçar. Zıplayarak üstünden atlanabilir.

enum Kind { WOLF, BEAR }

const STATS := {
	Kind.WOLF: {"name": "Kurt", "speed": 10.5, "aggro": 30.0, "damage": 7.0, "reach": 1.4, "height": 1.0},
	Kind.BEAR: {"name": "Ayı", "speed": 8.0, "aggro": 26.0, "damage": 18.0, "reach": 1.9, "height": 1.7},
}
const FIRE_FEAR_RANGE := 14.0
const MAX_CHASE_TIME := 10.0

var kind := Kind.WOLF
var terrain: TerrainGen
var home := Vector3.ZERO
var state := "idle"
var vel2 := Vector2.ZERO

var _cooldown := 0.0
var _chase_time := 0.0
var _flee_time := 0.0
var _wander := Vector2.ZERO
var _wander_time := 0.0
var _phase := 0.0
var _legs: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()


func setup(p_kind: Kind, p_terrain: TerrainGen, at: Vector3, seed_value: int) -> void:
	kind = p_kind
	terrain = p_terrain
	home = at
	position = at
	_rng.seed = seed_value
	_build_visual()


func stat(key: String) -> Variant:
	return STATS[kind][key]


## Bir simülasyon adımı. Saldırı olursa hasarı oyuncuya uygular.
func tick(delta: float, player: Player) -> void:
	var pp := player.physics.pos
	var to := Vector2(pp.x - position.x, pp.z - position.z)
	var d := to.length()
	var speed: float = stat("speed")
	var fire_near := _fire_nearby()
	var player_down := player.health.is_dead
	_cooldown -= delta

	var target := Vector2.ZERO
	match state:
		"idle":
			_wander_time -= delta
			if _wander_time <= 0.0:
				_wander_time = _rng.randf_range(2.0, 5.0)
				var back := Vector2(home.x - position.x, home.z - position.z)
				_wander = (back * 0.15 + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1))).limit_length(1.0) * 1.2
			target = _wander
			if d < stat("aggro") and not player_down and not fire_near:
				state = "chase"
				_chase_time = 0.0
				if kind == Kind.BEAR:
					EventBus.message.emit("Ayı seni fark etti!")
					Sfx.play_at("roar", global_position, 2.0)
				else:
					EventBus.message.emit("Kurtlar peşinde!")
					Sfx.play_at("howl", global_position, 0.0)
		"chase":
			_chase_time += delta
			target = to.normalized() * speed if d > 0.01 else Vector2.ZERO
			if fire_near:
				state = "flee"
				_flee_time = 4.0
			elif player_down or d > stat("aggro") * 2.2 or _chase_time > MAX_CHASE_TIME:
				state = "return"
		"flee":
			_flee_time -= delta
			target = -to.normalized() * speed * 0.8 if d > 0.01 else Vector2.ZERO
			if _flee_time <= 0.0 and not fire_near:
				state = "return"
		"return":
			var back := Vector2(home.x - position.x, home.z - position.z)
			target = back.normalized() * 3.0 if back.length() > 0.5 else Vector2.ZERO
			if back.length() < 3.0:
				state = "idle"

	vel2 = vel2.lerp(target, 1.0 - exp(-4.0 * delta))
	position.x += vel2.x * delta
	position.z += vel2.y * delta
	position.y = terrain.height(position.x, position.z)
	if vel2.length() > 0.3:
		rotation.y = atan2(vel2.x, vel2.y)
	_animate(delta)

	# Kendisinden hızlı kayan oyuncuyu ısıramaz; yavaşlayan ya da duran yakalanır.
	var outrunning := player.mounted and player.physics.speed() > speed + 1.0
	if state == "chase" and _cooldown <= 0.0 and d < stat("reach") and not outrunning \
			and pp.y < position.y + float(stat("height")) + 0.3 and not player_down:
		_cooldown = 1.8
		_attack(player)


func _attack(player: Player) -> void:
	var dmg: float = stat("damage")
	player.health.damage(dmg, "animal")
	Sfx.play("bite" if kind == Kind.WOLF else "roar", -2.0)
	if kind == Kind.BEAR and player.mounted:
		player.physics.vel *= 0.4  # Ayı pençesi yavaşlatır
	EventBus.message.emit("%s saldırdı! -%d can" % [stat("name"), int(dmg)])


func _fire_nearby() -> bool:
	for n in get_tree().get_nodes_in_group("campfire"):
		var f := n as Campfire
		if f and f.time_left > 0.0 and f.global_position.distance_to(global_position) < FIRE_FEAR_RANGE:
			return true
	return false


func _animate(delta: float) -> void:
	var spd := vel2.length()
	_phase += spd * delta * 2.2
	var amp := clampf(spd / 3.0, 0.0, 1.0) * 0.7
	for i in _legs.size():
		var offset := PI if i % 2 == 0 else 0.0
		if i >= 2:
			offset += PI * 0.5
		_legs[i].rotation.x = sin(_phase + offset) * amp


func _build_visual() -> void:
	var big := kind == Kind.BEAR
	var fur := Color(0.28, 0.19, 0.12) if big else Color(0.46, 0.46, 0.5)
	var dark := Color(0.15, 0.1, 0.07) if big else Color(0.28, 0.28, 0.3)
	var m := _mat(fur)
	var md := _mat(dark)
	var s := 1.6 if big else 1.0
	var leg_h := 0.55 * s
	var body_y := leg_h + 0.18 * s

	_box(Vector3(0.4, 0.42, 1.1) * Vector3(s * 1.3 if big else 1.0, s, s), Vector3(0, body_y, 0), m)
	_box(Vector3(0.3, 0.3, 0.4) * s, Vector3(0, body_y + 0.2 * s, 0.68 * s), m)
	_box(Vector3(0.16, 0.14, 0.24) * s, Vector3(0, body_y + 0.14 * s, 0.95 * s), md)
	for side in [-1.0, 1.0]:
		var ear_size := Vector3(0.08, 0.14, 0.06) if not big else Vector3(0.1, 0.1, 0.06)
		_box(ear_size * s, Vector3(side * 0.1 * s, body_y + 0.4 * s, 0.6 * s), md)
	if not big:
		var tail := _box(Vector3(0.1, 0.1, 0.5), Vector3(0, body_y + 0.1, -0.7), m)
		tail.rotation.x = 0.6

	var lx := 0.15 * s * (1.3 if big else 1.0)
	for pos in [Vector3(-lx, 0, 0.4 * s), Vector3(lx, 0, 0.4 * s), Vector3(-lx, 0, -0.4 * s), Vector3(lx, 0, -0.4 * s)]:
		var pivot := Node3D.new()
		pivot.position = Vector3(pos.x, leg_h, pos.z)
		add_child(pivot)
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.11, leg_h, 0.11) * Vector3(s, 1, s)
		leg.mesh = lm
		leg.material_override = md
		leg.position.y = -leg_h * 0.5
		pivot.add_child(leg)
		_legs.append(pivot)


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	add_child(mi)
	return mi


static func _mat(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = 0.95
	return mat
