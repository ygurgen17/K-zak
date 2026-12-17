class_name Wildlife
extends Node3D
## Hayvanları yerleştirir ve çalıştırır: kurt sürüleri, ayılar, geyik ve
## karaca sürüleri; kaçış bölümünde pusu kurtları. Ölen hayvanlardan
## altın ve et düşer.

const ACTIVE_RANGE := 170.0

var terrain: TerrainGen
var player: Player
var pickups: Pickups
var world: World
var active := true
var animals: Array[Animal] = []
## true: hayvanlar oyuncunun önünde üretilir (sonsuz mod).
var lazy := false
var _specs: Array = []  # [z, kind, pos, ambush]
var _si := 0
## Son sert inişten sonra kısa süre gürültü büyür (geyikler kaçar).
var _landing_noise := 0.0


func setup(p_terrain: TerrainGen, p_world: World, p_player: Player, p_pickups: Pickups, level: Dictionary) -> void:
	terrain = p_terrain
	world = p_world
	player = p_player
	pickups = p_pickups
	EventBus.player_landed.connect(func(impact: float) -> void:
		if impact > 4.0:
			_landing_noise = 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.seed_value * 13 + 5

	var z := 220.0 if level["wolf_spacing"] < 5000.0 else INF
	while z < TerrainGen.LENGTH - 100.0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var cx := terrain.center_x(z) + side * rng.randf_range(18.0, 40.0)
		for i in rng.randi_range(2, 3):
			_queue(Animal.Kind.WOLF, Vector3(cx + rng.randf_range(-4, 4), 0, z + rng.randf_range(-5, 5)), false)
		z += level["wolf_spacing"] * rng.randf_range(0.8, 1.2)

	z = 450.0 if level["bear_spacing"] < 5000.0 else INF
	while z < TerrainGen.LENGTH - 100.0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		_queue(Animal.Kind.BEAR, Vector3(terrain.center_x(z) + side * rng.randf_range(15.0, 35.0), 0, z), false)
		z += level["bear_spacing"] * rng.randf_range(0.8, 1.2)

	z = 140.0
	while z < TerrainGen.LENGTH - 100.0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var cx := terrain.center_x(z) + side * rng.randf_range(10.0, 30.0)
		for i in rng.randi_range(3, 5):
			_queue(Animal.Kind.DEER, Vector3(cx + rng.randf_range(-6, 6), 0, z + rng.randf_range(-6, 6)), false)
		z += level["deer_spacing"] * rng.randf_range(0.8, 1.2)

	if level.get("ambush", false):
		_place_ambushes(rng)
	_specs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_materialize(INF if not lazy else 250.0)


func _queue(kind: Animal.Kind, at: Vector3, is_ambush: bool) -> void:
	_specs.append([at.z, kind, at, is_ambush])


func _materialize(up_to_z: float) -> void:
	while _si < _specs.size() and float(_specs[_si][0]) < up_to_z:
		var sp: Array = _specs[_si]
		var a := spawn(sp[1], sp[2])
		a.ambush = sp[3]
		_si += 1


## Pusu: pistin yakınındaki ağaçların arkasına saklanmış kurtlar.
func _place_ambushes(rng: RandomNumberGenerator) -> void:
	var z := 160.0
	while z < TerrainGen.LENGTH - 80.0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var x := terrain.center_x(z) + side * rng.randf_range(9.0, 16.0)
		for i in rng.randi_range(2, 3):
			_queue(Animal.Kind.WOLF, Vector3(x + rng.randf_range(-2, 2), 0, z + rng.randf_range(-3, 3)), true)
		z += rng.randf_range(130.0, 200.0)


func spawn(kind: Animal.Kind, at: Vector3) -> Animal:
	at.y = terrain.height(at.x, at.z)
	var a := Animal.new()
	a.world = world
	a.setup(kind, terrain, at, animals.size() * 97 + terrain.seed_value)
	add_child(a)
	animals.append(a)
	a.died.connect(_on_died)
	return a


## Oyuncunun önündeki / yakınındaki canlı hayvan (silah menzilinde).
func nearest_alive(at: Vector3, reach: float) -> Animal:
	var best: Animal = null
	var best_d := reach
	for a in animals:
		if not is_instance_valid(a) or a.is_dead():
			continue
		var d := Vector2(a.position.x - at.x, a.position.z - at.z).length() - float(a.stat("radius"))
		if d < best_d:
			best_d = d
			best = a
	return best


## Oyuncunun çıkardığı ses: hız, gaz, sert iniş. Yarıçap (m).
func noise_radius() -> float:
	if not player.mounted:
		return 6.0
	var r := 10.0 + player.physics.speed() * 1.4
	if player.physics.gassing:
		r += 15.0
	r += _landing_noise * 30.0
	return r


func _on_died(a: Animal) -> void:
	var gold: int = a.stat("gold")
	Profile.add_gold(gold)
	for i in int(a.stat("meat")):
		pickups.spawn_drop(ItemDB.MEAT, a.position + Vector3(i * 0.8, 0, 0))
	EventBus.animal_killed.emit(a.display_name(), gold)


func _physics_process(delta: float) -> void:
	if player == null or not active:
		return
	_landing_noise = move_toward(_landing_noise, 0.0, delta)
	var pz := player.physics.pos.z
	if lazy:
		_materialize(pz + 250.0)
	var noise := noise_radius()
	for i in range(animals.size() - 1, -1, -1):
		var a := animals[i]
		if not is_instance_valid(a):
			animals.remove_at(i)
			continue
		if lazy and a.position.z < pz - 200.0:
			a.queue_free()
			animals.remove_at(i)
			continue
		var near := absf(a.position.z - pz) < ACTIVE_RANGE
		a.visible = near
		if near:
			var safe := Cabin.nearest_in_range(get_tree(), a.global_position, Cabin.SAFE_RANGE) != null
			a.tick(delta, player, noise, safe)
