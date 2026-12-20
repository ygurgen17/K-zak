class_name RandomEvents
extends Node
## Rastgele olaylar: kurt baskını, kaya düşmesi, sis, kayıp hazine.

const MIN_GAP := 70.0
const MAX_GAP := 120.0

var player: Player
var wildlife: Wildlife
var world: World
var terrain: TerrainGen
var pickups: Pickups
var day_night: DayNight
var active := true
var survival := true

var _timer := 60.0
var _fog_t := 0.0
var _rng := RandomNumberGenerator.new()
var _rocks: Array[Dictionary] = []
## Test / istatistik
var fired: Array[String] = []


func _ready() -> void:
	_rng.randomize()
	_timer = _rng.randf_range(45.0, 80.0)


func _physics_process(delta: float) -> void:
	_update_rocks(delta)
	if _fog_t > 0.0:
		_fog_t -= delta
		if _fog_t <= 0.0 and day_night:
			day_night.event_fog = 0.0
	if not active or player == null or not player.controls_enabled or player.inside:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = _rng.randf_range(MIN_GAP, MAX_GAP)
		var pool: Array[String] = ["rockfall", "treasure", "fog"]
		if survival:
			pool.append("wolves")
			pool.append("wolves")
		trigger(pool[_rng.randi() % pool.size()])


func trigger(kind: String) -> void:
	fired.append(kind)
	match kind:
		"wolves":
			_wolf_raid()
		"rockfall":
			_rockfall()
		"treasure":
			_treasure()
		"fog":
			_fog()


func _ahead(dist: float) -> Vector3:
	var p := player.physics.pos
	var z := minf(p.z + dist, TerrainGen.LENGTH - 10.0)
	return Vector3(terrain.center_x(z), 0.0, z)


## Arkadan 3 kurt saldırır.
func _wolf_raid() -> void:
	var p := player.physics.pos
	for i in 3:
		var at := Vector3(p.x + (i - 1) * 4.0, 0, p.z - 22.0 - i * 3.0)
		var a := wildlife.spawn(Animal.Kind.WOLF, at)
		a.state = "chase"
	Sfx.play("howl", -2.0)
	EventBus.message.emit("OLAY: Kurt baskını! Arkandan 3 kurt geliyor")


## Önüne kaya yağar: kayalar engel olur, yolun bir yanı açık kalır.
func _rockfall() -> void:
	var c := _ahead(70.0)
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var width := TerrainGen.road if TerrainGen.journey else 14.0
	for i in 5:
		var x := c.x + side * _rng.randf_range(0.0, width) * (1.0 if i % 2 == 0 else 0.6)
		var z := c.z + _rng.randf_range(-6.0, 6.0)
		_drop_rock(Vector3(x, terrain.height(x, z), z), _rng.randf_range(0.8, 1.5))
	Sfx.play("land", 0.0, 0.0)
	EventBus.message.emit("OLAY: Kaya düşmesi! %d m ileride, %s taraf açık" % [70, "sağ" if side > 0.0 else "sol"])


func _drop_rock(ground: Vector3, size: float) -> void:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 1.6
	sm.radial_segments = 7
	sm.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.4, 0.44)
	sm.material = mat
	m.mesh = sm
	m.position = ground + Vector3(0, 25.0, 0)
	add_child(m)
	_rocks.append({"node": m, "ground": ground, "size": size, "landed": false})


func _update_rocks(delta: float) -> void:
	for r in _rocks:
		if r["landed"]:
			continue
		var n: Node3D = r["node"]
		n.position.y -= 30.0 * delta
		var g: Vector3 = r["ground"]
		if n.position.y <= g.y + r["size"] * 0.5:
			n.position.y = g.y + r["size"] * 0.5
			r["landed"] = true
			world.add_obstacle(Vector4(g.x, g.z, r["size"], g.y + r["size"] * 1.2))
			if Vector2(g.x - player.physics.pos.x, g.z - player.physics.pos.z).length() < r["size"] + 1.0:
				player.health.damage(20.0, "rock")


## Yolda kayıp bir çanta: altın ve eşyalar.
func _treasure() -> void:
	var c := _ahead(60.0)
	c.y = terrain.height(c.x, c.z)
	for i in 3:
		pickups.spawn_drop([ItemDB.FOOD, ItemDB.MEDKIT, ItemDB.WOOD, ItemDB.BANDAGE][_rng.randi() % 4], c + Vector3((i - 1) * 1.2, 0, 0))
	var g := _rng.randi_range(25, 60)
	Profile.add_gold(g)
	Sfx.play("coin", -2.0)
	EventBus.message.emit("OLAY: Kayıp bir dağcı çantası buldun! +%d altın, ileride eşyalar var" % g)


## Yoğun sis: görüş azalır.
func _fog() -> void:
	if day_night == null:
		return
	day_night.event_fog = 0.045
	_fog_t = 35.0
	EventBus.message.emit("OLAY: Yoğun sis çöktü. Yavaşla, önünü göremiyorsun")
