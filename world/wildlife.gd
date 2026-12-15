class_name Wildlife
extends Node3D
## Pist boyunca kurt sürüleri ve ayılar yerleştirir, yakındakileri çalıştırır.

const ACTIVE_RANGE := 170.0

var terrain: TerrainGen
var player: Player
var active := true
var animals: Array[Animal] = []


func setup(p_terrain: TerrainGen, p_player: Player, level: Dictionary) -> void:
	terrain = p_terrain
	player = p_player
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.seed_value * 13 + 5

	var z := 220.0
	while z < TerrainGen.LENGTH - 100.0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var cx := terrain.center_x(z) + side * rng.randf_range(18.0, 40.0)
		for i in rng.randi_range(2, 3):
			spawn(Animal.Kind.WOLF, Vector3(cx + rng.randf_range(-4, 4), 0, z + rng.randf_range(-5, 5)))
		z += level["wolf_spacing"] * rng.randf_range(0.8, 1.2)

	z = 450.0
	while z < TerrainGen.LENGTH - 100.0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		spawn(Animal.Kind.BEAR, Vector3(terrain.center_x(z) + side * rng.randf_range(15.0, 35.0), 0, z))
		z += level["bear_spacing"] * rng.randf_range(0.8, 1.2)


func spawn(kind: Animal.Kind, at: Vector3) -> Animal:
	at.y = terrain.height(at.x, at.z)
	var a := Animal.new()
	a.setup(kind, terrain, at, animals.size() * 97 + terrain.seed_value)
	add_child(a)
	animals.append(a)
	return a


func _physics_process(delta: float) -> void:
	if player == null or not active:
		return
	var pz := player.physics.pos.z
	for a in animals:
		var near := absf(a.position.z - pz) < ACTIVE_RANGE
		a.visible = near
		if near:
			a.tick(delta, player)
