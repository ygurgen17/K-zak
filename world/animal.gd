class_name Animal
extends Node3D
## Vahşi hayvan: kurt, ayı, geyik / karaca.
## - Kurt ve ayı: oyuncu yaklaşınca kovalar, yetişirse saldırır; ateşten
##   ve kulübeden korkar. Hızlı kayan oyuncuyu ısıramaz.
## - Geyik / karaca: saldırmaz, sesten (hız, gaz, sert iniş) kaçar.
## - Hepsinin canı vardır: silahla vurulabilir. Büyüklüğe göre çarpışma:
##   küçük hayvanı hızla devirirsin, büyük hayvana çarparsan sen düşersin.

enum Kind { WOLF, BEAR, DEER, BOAR, RABBIT, FOX, EAGLE }

const STATS := {
	Kind.WOLF: {"name": "Kurt", "speed": 10.5, "aggro": 30.0, "damage": 7.0, "reach": 1.4,
		"height": 1.0, "hp": 2, "radius": 0.8, "gold": 30, "meat": 1},
	Kind.BEAR: {"name": "Ayı", "speed": 8.0, "aggro": 26.0, "damage": 18.0, "reach": 1.9,
		"height": 1.7, "hp": 6, "radius": 1.3, "gold": 120, "meat": 3},
	Kind.BOAR: {"name": "Yaban domuzu", "speed": 11.5, "aggro": 24.0, "damage": 12.0, "reach": 1.5,
		"height": 1.0, "hp": 3, "radius": 0.9, "gold": 40, "meat": 2},
	Kind.RABBIT: {"name": "Tavşan", "speed": 9.0, "aggro": 0.0, "damage": 0.0, "reach": 0.0,
		"height": 0.5, "hp": 1, "radius": 0.4, "gold": 10, "meat": 1},
	Kind.FOX: {"name": "Tilki", "speed": 12.0, "aggro": 0.0, "damage": 0.0, "reach": 0.0,
		"height": 0.7, "hp": 1, "radius": 0.5, "gold": 20, "meat": 1},
	Kind.EAGLE: {"name": "Kartal", "speed": 18.0, "aggro": 35.0, "damage": 8.0, "reach": 1.6,
		"height": 99.0, "hp": 1, "radius": 0.7, "gold": 35, "meat": 1},
	Kind.DEER: {"name": "Geyik", "speed": 13.0, "aggro": 0.0, "damage": 0.0, "reach": 0.0,
		"height": 1.5, "hp": 1, "radius": 0.9, "gold": 20, "meat": 2},
}
const FIRE_FEAR_RANGE := 14.0
const MAX_CHASE_TIME := 10.0
## Bu hızın üstünde küçük hayvana çarpmak onu devirir (m/s ≈ 32 km/sa).
const RAM_SPEED := 9.0

signal died(animal: Animal)

## 0..1 gece: kurt ve ayı daha uzaktan fark eder.
static var night := 0.0

var kind := Kind.WOLF
var terrain: TerrainGen
var world: World
var home := Vector3.ZERO
var state := "idle"
var vel2 := Vector2.ZERO
var hp := 1
## Pusu: kısa mesafede aniden saldırır (kaçış bölümü).
var ambush := false
## Geyik: küçük (karaca) mı?
var small := false
## Boss: büyük, dayanıklı, çok altın.
var boss_name := ""

var _cooldown := 0.0
var _chase_time := 0.0
var _flee_time := 0.0
var _stun := 0.0
var _dead_time := 0.0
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
	small = kind == Kind.DEER and _rng.randf() < 0.5
	hp = stat("hp")
	if Profile.hard:
		hp = int(ceil(hp * 1.5))
	_build_visual()


func stat(key: String) -> Variant:
	return STATS[kind][key]


func make_boss(p_name: String, size: float, hp_mult: int) -> void:
	boss_name = p_name
	hp *= hp_mult
	scale = Vector3.ONE * size
	var tag := Label3D.new()
	tag.text = p_name
	tag.font_size = 56
	tag.pixel_size = 0.008
	tag.outline_size = 12
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color(1.0, 0.35, 0.25)
	tag.position = Vector3(0, stat("height") + 0.9, 0)
	add_child(tag)


func gold_value() -> int:
	return int(stat("gold")) * (5 if boss_name != "" else 1)


func display_name() -> String:
	if boss_name != "":
		return boss_name
	if kind == Kind.DEER:
		return "Karaca" if small else "Geyik"
	return stat("name")


func is_dead() -> bool:
	return state == "dead"


## Silah vuruşu. from: vuranın konumu.
func take_hit(damage: int, from: Vector3) -> void:
	if is_dead() or damage <= 0:
		return
	hp -= damage
	var away := Vector2(position.x - from.x, position.z - from.z).normalized()
	vel2 = away * 6.0
	_stun = 0.6
	if hp <= 0:
		_die()
	elif kind == Kind.DEER:
		state = "flee"
		_flee_time = 5.0
	elif kind == Kind.WOLF and hp == 1:
		state = "flee"
		_flee_time = 3.0


func _die() -> void:
	state = "dead"
	_dead_time = 0.0
	vel2 = Vector2.ZERO
	died.emit(self)


## Bir simülasyon adımı.
func tick(delta: float, player: Player, noise_radius: float, safe_zone: bool) -> void:
	if is_dead():
		_dead_time += delta
		rotation.z = lerpf(rotation.z, PI * 0.5, 1.0 - exp(-6.0 * delta))
		if kind == Kind.EAGLE:
			position.y = move_toward(position.y, terrain.height(position.x, position.z) + 0.3, 15.0 * delta)
		if _dead_time > 8.0:
			queue_free()
		return

	var pp := player.physics.pos
	var to := Vector2(pp.x - position.x, pp.z - position.z)
	var d := to.length()
	var speed: float = stat("speed")
	var fear := _fire_nearby() or safe_zone
	var player_down := player.health.is_dead
	_cooldown -= delta
	_stun -= delta

	if kind == Kind.EAGLE:
		_eagle(delta, player)
		return
	var target := Vector2.ZERO
	if kind == Kind.DEER or kind == Kind.RABBIT:
		target = _deer_brain(delta, to, d, speed, noise_radius * (0.6 if kind == Kind.RABBIT else 1.0))
	elif kind == Kind.FOX:
		target = _fox_brain(delta, to, d, speed, player)
	else:
		target = _predator_brain(delta, to, d, speed, fear, player_down)

	if _stun > 0.0:
		target = Vector2.ZERO
	vel2 = vel2.lerp(target, 1.0 - exp(-4.0 * delta))
	position.x += vel2.x * delta
	position.z += vel2.y * delta
	if world and vel2.length() > 0.3:
		_avoid_obstacles()
	position.y = terrain.height(position.x, position.z)
	if vel2.length() > 0.3:
		rotation.y = atan2(vel2.x, vel2.y)
	_animate(delta)
	_collide_with_player(player, d)
	_check_traps()

	if kind != Kind.DEER and state == "chase" and _cooldown <= 0.0 and d < stat("reach") and not player_down:
		# Kendisinden hızlı kayan oyuncuyu ısıramaz; yavaşlayan ya da duran yakalanır.
		var outrunning := player.mounted and player.physics.speed() > speed + 1.0
		if not outrunning and pp.y < position.y + float(stat("height")) + 0.3:
			_cooldown = 1.8
			_attack(player)


func _predator_brain(delta: float, to: Vector2, d: float, speed: float, fear: bool, player_down: bool) -> Vector2:
	var aggro: float = 20.0 if ambush else float(stat("aggro")) * (1.0 + 0.4 * night)
	match state:
		"idle":
			if d < aggro and not player_down and not fear:
				state = "chase"
				_chase_time = 0.0
				if ambush:
					vel2 = to.normalized() * speed  # Pusudan ani sıçrayış
					EventBus.message.emit("Pusu! Kurtlar saldırıyor!")
					Sfx.play_at("howl", global_position, 3.0)
				elif kind == Kind.BEAR:
					EventBus.message.emit("Ayı seni fark etti!")
					Sfx.play_at("roar", global_position, 2.0)
				else:
					EventBus.message.emit("Kurtlar peşinde!")
					Sfx.play_at("howl", global_position, 0.0)
				EventBus.hint.emit("predator", "Kurtlardan GAZ ile kaç ya da VUR ile savaş")
			return _wander_step(delta)
		"chase":
			_chase_time += delta
			if fear:
				state = "flee"
				_flee_time = 4.0
			elif player_down or d > aggro * 2.2 or _chase_time > MAX_CHASE_TIME:
				state = "return"
			return to.normalized() * speed if d > 0.01 else Vector2.ZERO
		"flee":
			_flee_time -= delta
			if _flee_time <= 0.0 and not fear:
				state = "return"
			return -to.normalized() * speed * 0.8 if d > 0.01 else Vector2.ZERO
		"return":
			var back := Vector2(home.x - position.x, home.z - position.z)
			if back.length() < 3.0:
				state = "idle"
			return back.normalized() * 3.0 if back.length() > 0.5 else Vector2.ZERO
	return Vector2.ZERO


## Geyik: sesi duyunca (gürültü yarıçapı içinde) kaçar.
func _deer_brain(delta: float, to: Vector2, d: float, speed: float, noise_radius: float) -> Vector2:
	if state == "flee":
		_flee_time -= delta
		if _flee_time <= 0.0:
			state = "return"
		return -to.normalized() * speed if d > 0.01 else Vector2.ZERO
	if d < noise_radius:
		state = "flee"
		_flee_time = 4.0
		EventBus.hint.emit("deer", "Geyikler sesten kaçar: frenle yavaşça yaklaş")
		return -to.normalized() * speed
	if state == "return":
		var back := Vector2(home.x - position.x, home.z - position.z)
		if back.length() < 3.0:
			state = "idle"
		return back.normalized() * 2.5 if back.length() > 0.5 else Vector2.ZERO
	return _wander_step(delta)


## Tilki: ürkek ama meraklı. İnmiş oyuncunun çantasından yiyecek çalar.
func _fox_brain(delta: float, to: Vector2, d: float, speed: float, player: Player) -> Vector2:
	if state == "flee":
		_flee_time -= delta
		if _flee_time <= 0.0:
			state = "return"
		return -to.normalized() * speed if d > 0.01 else Vector2.ZERO
	if player.mounted and d < 18.0:
		state = "flee"
		_flee_time = 3.0
		return -to.normalized() * speed
	if not player.mounted and d < 25.0 and (player.inventory.has(ItemDB.MEAT) or player.inventory.has(ItemDB.FOOD)):
		if d < 1.4:
			var item := ItemDB.MEAT if player.inventory.has(ItemDB.MEAT) else ItemDB.FOOD
			player.inventory.take(item)
			EventBus.message.emit("Tilki %s çaldı!" % ItemDB.display_name(item).to_lower())
			EventBus.hint.emit("fox", "Tilkiler yiyecek çalar: yaklaşınca VUR")
			state = "flee"
			_flee_time = 6.0
			return -to.normalized() * speed
		return to.normalized() * 4.0  # Sinsice yaklaşır
	if state == "return":
		var back := Vector2(home.x - position.x, home.z - position.z)
		if back.length() < 3.0:
			state = "idle"
		return back.normalized() * 2.5 if back.length() > 0.5 else Vector2.ZERO
	return _wander_step(delta)


var _orbit := 0.0
var _alt := 14.0


## Kartal: pistin üstünde süzülür, havadaki (zıplayan) oyuncuya dalış yapar.
func _eagle(delta: float, player: Player) -> void:
	_cooldown -= delta
	_stun -= delta
	_phase += delta * 9.0
	for i in _legs.size():
		_legs[i].rotation.z = sin(_phase) * 0.6 * (1.0 if i == 0 else -1.0)
	var pp := player.physics.pos
	var ground := terrain.height(position.x, position.z)
	match state:
		"idle":
			_orbit += delta * 0.5
			var c := Vector3(home.x + cos(_orbit) * 14.0, 0, home.z + sin(_orbit) * 14.0)
			c.y = terrain.height(c.x, c.z) + _alt
			_move3(c, 8.0, delta)
			var hd := Vector2(pp.x - position.x, pp.z - position.z).length()
			if hd < float(stat("aggro")) and not player.physics.grounded and player.mounted and _cooldown <= 0.0 and not player.health.is_dead:
				state = "dive"
				EventBus.message.emit("Kartal dalışta!")
				EventBus.hint.emit("eagle", "Kartallar havadayken saldırır: dalışta VUR ya da alçak kal")
				Sfx.play_at("howl", global_position, -2.0)
		"dive":
			_move3(pp + Vector3(0, 1.2, 0), float(stat("speed")), delta)
			if position.distance_to(pp + Vector3(0, 1.2, 0)) < float(stat("reach")):
				_attack(player)
				if player.mounted and not player.physics.grounded:
					player.physics.vel *= 0.75
				state = "climb"
				_cooldown = 6.0
			elif position.y < ground + 1.0 or _cooldown < -6.0:
				state = "climb"
		"climb":
			_move3(Vector3(home.x, terrain.height(home.x, home.z) + _alt, home.z), 10.0, delta)
			if position.y > ground + _alt - 2.0:
				state = "idle"


func _move3(target: Vector3, spd: float, delta: float) -> void:
	var dir := target - position
	if dir.length() > 0.05:
		position += dir.normalized() * minf(spd * delta, dir.length())
		rotation.y = atan2(dir.x, dir.z)


## Tuzağa basarsa yakalanır.
func _check_traps() -> void:
	for n in get_tree().get_nodes_in_group("trap"):
		var t := n as Trap
		if t and t.armed and Vector2(t.global_position.x - position.x, t.global_position.z - position.z).length() < 0.9 + float(stat("radius")) * 0.5:
			t.spring()
			if kind == Kind.BEAR:
				_stun = 5.0
				take_hit(2, t.global_position)
				EventBus.message.emit("Ayı tuzağa yakalandı!")
			else:
				hp = 0
				_die()
				EventBus.message.emit("%s tuzağa yakalandı!" % display_name())
			return


func _wander_step(delta: float) -> Vector2:
	_wander_time -= delta
	if _wander_time <= 0.0:
		_wander_time = _rng.randf_range(2.0, 5.0)
		var back := Vector2(home.x - position.x, home.z - position.z)
		_wander = (back * 0.15 + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1))).limit_length(1.0) * 1.2
	return _wander


## Ağaç ve büyük kayaların içinden geçmez; kenarından kayar.
func _avoid_obstacles() -> void:
	var r: float = stat("radius") * 0.6
	var p2 := Vector2(position.x, position.z)
	for o in world.obstacles_near(position.z):
		if o.w < position.y + 0.6:
			continue  # Alçak kaya: üstünden geçer
		var d := p2 - Vector2(o.x, o.y)
		var min_d := o.z + r
		var dl := d.length()
		if dl < min_d and dl > 0.0001:
			var n := d / dl
			p2 = Vector2(o.x, o.y) + n * min_d
			# Hızın engele doğru bileşenini sil: etrafından dolaşsın
			var into := vel2.dot(-n)
			if into > 0.0:
				vel2 += n * into
	position.x = p2.x
	position.z = p2.y


## Büyüklüğe göre çarpışma kuralı.
func _collide_with_player(player: Player, d: float) -> void:
	if not player.mounted or player.physics.is_crashed() or player.health.is_dead:
		return
	var r: float = stat("radius") + 0.4
	if d > r or player.physics.pos.y > position.y + float(stat("height")):
		return
	var spd := player.physics.speed()
	if spd < 4.0:
		return  # Yavaşken çarpışma sayılmaz (yalnızca ısırık / pençe)
	# Oyuncuyu hayvandan dışarı it: aynı çarpışma tekrarlanmasın.
	var away := Vector2(player.physics.pos.x - position.x, player.physics.pos.z - position.z)
	if away.length() > 0.001:
		away = away.normalized() * (r + 0.2)
		player.physics.pos.x = position.x + away.x
		player.physics.pos.z = position.z + away.y
	match kind:
		Kind.WOLF:
			if spd > RAM_SPEED:
				player.health.damage(3.0, "animal")
				EventBus.message.emit("Kurdu devirdin!")
				Sfx.play("crash", -4.0)
				hp = 0
				_die()
		Kind.DEER:
			# Orta boy: ikiniz de devrilirsiniz.
			player.knock_down("%s çarptın!" % ("Karacaya" if small else "Geyiğe"), 8.0)
			if small:
				take_hit(1, player.physics.pos)
			if not is_dead():
				_stun = 2.0
				state = "flee"
				_flee_time = 5.0
		Kind.BEAR:
			player.knock_down("Ayıya çarptın!", 15.0)
			_stun = 1.0
		Kind.BOAR:
			# Orta-büyük: domuz seni devirir
			player.knock_down("Yaban domuzuna çarptın!", 10.0)
			_stun = 1.0
		Kind.RABBIT, Kind.FOX:
			# Küçük: hızla çarparsan devrilir
			if spd > RAM_SPEED * 0.6:
				EventBus.message.emit("%s devrildi!" % display_name())
				hp = 0
				_die()


func _attack(player: Player) -> void:
	var dmg: float = stat("damage")
	player.health.damage(dmg, "animal")
	if kind == Kind.BEAR and player.mounted:
		player.physics.vel *= 0.4  # Ayı pençesi yavaşlatır
	Sfx.play("bite" if kind != Kind.BEAR else "roar", -2.0)
	EventBus.message.emit("%s saldırdı! -%d can" % [display_name(), int(dmg)])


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
	var fur: Color
	var dark: Color
	var s := 1.0
	var leg_scale := 1.0
	var body_w := 1.0
	match kind:
		Kind.BEAR:
			fur = Color(0.28, 0.19, 0.12)
			dark = Color(0.15, 0.1, 0.07)
			s = 1.6
			body_w = 1.3
		Kind.BOAR:
			fur = Color(0.25, 0.18, 0.13)
			dark = Color(0.12, 0.09, 0.07)
			s = 0.95
			body_w = 1.3
			leg_scale = 0.7
		Kind.RABBIT:
			fur = Color(0.93, 0.93, 0.95)
			dark = Color(0.75, 0.72, 0.72)
			s = 0.38
			leg_scale = 0.8
		Kind.FOX:
			fur = Color(0.9, 0.45, 0.12)
			dark = Color(0.2, 0.12, 0.08)
			s = 0.7
		Kind.EAGLE:
			_build_eagle()
			return
		Kind.DEER:
			fur = Color(0.62, 0.42, 0.25) if small else Color(0.5, 0.33, 0.2)
			dark = Color(0.3, 0.2, 0.12)
			s = 0.85 if small else 1.15
			leg_scale = 1.7
		_:
			fur = Color(0.46, 0.46, 0.5)
			dark = Color(0.28, 0.28, 0.3)
	var m := _mat(fur)
	var md := _mat(dark)
	var leg_h := 0.55 * s * leg_scale
	var body_y := leg_h + 0.18 * s

	_box(Vector3(0.4 * body_w, 0.42, 1.1) * s, Vector3(0, body_y, 0), m)
	var neck_up := 0.45 * s if kind == Kind.DEER else 0.2 * s
	_box(Vector3(0.3, 0.3, 0.4) * s, Vector3(0, body_y + neck_up, 0.68 * s), m)
	_box(Vector3(0.16, 0.14, 0.24) * s, Vector3(0, body_y + neck_up - 0.06 * s, 0.95 * s), md)
	if kind == Kind.DEER:
		_box(Vector3(0.14, 0.5, 0.14) * s, Vector3(0, body_y + 0.25 * s, 0.55 * s), m)
		if not small:
			# Boynuzlar
			for side in [-1.0, 1.0]:
				var a := _box(Vector3(0.05, 0.5, 0.05), Vector3(side * 0.14 * s, body_y + neck_up + 0.4 * s, 0.6 * s), md)
				a.rotation.z = side * 0.4
				var b := _box(Vector3(0.04, 0.25, 0.04), Vector3(side * 0.26 * s, body_y + neck_up + 0.55 * s, 0.72 * s), md)
				b.rotation.x = 0.6
	for side in [-1.0, 1.0]:
		var ear_size := Vector3(0.1, 0.1, 0.06) if kind == Kind.BEAR else Vector3(0.08, 0.14, 0.06)
		_box(ear_size * s, Vector3(side * 0.1 * s, body_y + neck_up + 0.2 * s, 0.6 * s), md)
	if kind == Kind.BOAR:
		for side in [-1.0, 1.0]:
			var tusk := _box(Vector3(0.04, 0.16, 0.04), Vector3(side * 0.1 * s, body_y + neck_up - 0.12 * s, 1.0 * s), _mat(Color(0.95, 0.92, 0.85)))
			tusk.rotation.x = -0.5
	if kind == Kind.RABBIT:
		for side in [-1.0, 1.0]:
			_box(Vector3(0.05, 0.25, 0.04), Vector3(side * 0.05, body_y + neck_up + 0.2, 0.25), m)
	if kind == Kind.FOX:
		var ft := _box(Vector3(0.16, 0.16, 0.6), Vector3(0, body_y + 0.05, -0.75 * s), m)
		ft.rotation.x = 0.4
	if kind == Kind.WOLF:
		var tail := _box(Vector3(0.1, 0.1, 0.5), Vector3(0, body_y + 0.1, -0.7), m)
		tail.rotation.x = 0.6

	var lx := 0.15 * s * body_w
	for pos in [Vector3(-lx, 0, 0.4 * s), Vector3(lx, 0, 0.4 * s), Vector3(-lx, 0, -0.4 * s), Vector3(lx, 0, -0.4 * s)]:
		var pivot := Node3D.new()
		pivot.position = Vector3(pos.x, leg_h, pos.z)
		add_child(pivot)
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.11 * s * body_w, leg_h, 0.11 * s)
		leg.mesh = lm
		leg.material_override = md
		leg.position.y = -leg_h * 0.5
		pivot.add_child(leg)
		_legs.append(pivot)


func _build_eagle() -> void:
	var brown := _mat(Color(0.35, 0.22, 0.12))
	var white := _mat(Color(0.95, 0.95, 0.92))
	var beak := _mat(Color(0.95, 0.75, 0.15))
	_box(Vector3(0.35, 0.3, 0.9), Vector3.ZERO, brown)
	_box(Vector3(0.24, 0.24, 0.26), Vector3(0, 0.12, 0.52), white)
	_box(Vector3(0.08, 0.08, 0.14), Vector3(0, 0.08, 0.7), beak)
	_box(Vector3(0.4, 0.06, 0.3), Vector3(0, 0, -0.55), brown)
	for side in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.position = Vector3(side * 0.15, 0.05, 0)
		add_child(wing)
		var w := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(1.3, 0.05, 0.5)
		w.mesh = wm
		w.material_override = brown
		w.position = Vector3(side * 0.65, 0, 0)
		wing.add_child(w)
		_legs.append(wing)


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
