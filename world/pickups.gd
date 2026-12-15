class_name Pickups
extends Node3D
## Pist boyunca toplanabilir eşyalar: besin, ilk yardım, çakmak.
## Üzerinden geçince otomatik alınır.

const PICK_RADIUS := 2.4
const VIEW := 220.0

## Eşyalar arası mesafe aralığı (m).
var spacing := Vector2(32.0, 55.0)
var terrain: TerrainGen
var world: World
var player: Player

## Her kayıt: {"id", "node", "base_y"}
var _items: Array[Dictionary] = []
var _t := 0.0


func setup(p_terrain: TerrainGen, p_world: World, p_player: Player) -> void:
	terrain = p_terrain
	world = p_world
	player = p_player
	_spawn_all()


func remaining() -> int:
	return _items.size()


func _spawn_all() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.seed_value * 77 + 3
	var z := 50.0
	var n := 0
	while z < TerrainGen.LENGTH - 30.0:
		var roll := rng.randf()
		var id := ItemDB.FOOD
		if n == 1:
			id = ItemDB.LIGHTER  # İlk çakmak erken gelsin
		elif roll < 0.18:
			id = ItemDB.MEDKIT
		elif roll < 0.48:
			id = ItemDB.LIGHTER
		var x := terrain.center_x(z) + rng.randf_range(-30.0, 30.0)
		x = _free_spot(x, z)
		_spawn(id, x, z)
		n += 1
		z += rng.randf_range(spacing.x, spacing.y)


## Engellerin ve rampaların üstüne düşmesin.
func _free_spot(x: float, z: float) -> float:
	for attempt in 8:
		var clear := not terrain.near_kicker(x, z)
		if clear:
			for o in world.obstacles_near(z):
				if Vector2(o.x - x, o.y - z).length() < o.z + 2.5:
					clear = false
					break
		if clear:
			return x
		x += 4.0 if attempt % 2 == 0 else -9.0
	return x


func _spawn(id: String, x: float, z: float) -> void:
	var root := Node3D.new()
	var y := terrain.height(x, z)
	root.position = Vector3(x, y + 1.0, z)
	var col := ItemDB.color(id)
	var body := MeshInstance3D.new()
	body.mesh = _mesh_for(id)
	body.material_override = _mat(col, 0.25)
	root.add_child(body)
	if id == ItemDB.MEDKIT:
		var cross := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(0.62, 0.14, 0.5)
		cross.mesh = cb
		cross.material_override = _mat(Color(1, 1, 1), 0.0)
		root.add_child(cross)
		var cross2 := MeshInstance3D.new()
		var cb2 := BoxMesh.new()
		cb2.size = Vector3(0.14, 0.42, 0.5)
		cross2.mesh = cb2
		cross2.material_override = cross.material_override
		root.add_child(cross2)
	# Uzaktan görünen ışık sütunu
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.06
	bm.bottom_radius = 0.06
	bm.height = 5.0
	beam.mesh = bm
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.45)
	beam.material_override = beam_mat
	beam.position.y = 2.2
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	for c in root.get_children():
		(c as GeometryInstance3D).visibility_range_end = VIEW
	add_child(root)
	_items.append({"id": id, "node": root, "base_y": y + 1.0})


func _mesh_for(id: String) -> Mesh:
	match id:
		ItemDB.FOOD:
			var c := CylinderMesh.new()
			c.top_radius = 0.26
			c.bottom_radius = 0.26
			c.height = 0.45
			c.radial_segments = 12
			return c
		ItemDB.MEDKIT:
			var b := BoxMesh.new()
			b.size = Vector3(0.75, 0.55, 0.45)
			return b
		_:
			var l := BoxMesh.new()
			l.size = Vector3(0.2, 0.5, 0.1)
			return l


func _physics_process(delta: float) -> void:
	_t += delta
	if player == null:
		return
	var p := player.physics.pos
	for i in range(_items.size() - 1, -1, -1):
		var it: Dictionary = _items[i]
		var node: Node3D = it["node"]
		if absf(node.position.z - p.z) > VIEW:
			continue
		node.rotation.y = _t * 2.0
		node.position.y = it["base_y"] + sin(_t * 3.0 + i) * 0.15
		var d := Vector2(node.position.x - p.x, node.position.z - p.z).length()
		if d < PICK_RADIUS and absf(node.position.y - p.y) < 3.0:
			player.inventory.add(it["id"])
			EventBus.item_picked.emit(it["id"], 1)
			node.queue_free()
			_items.remove_at(i)


static func _mat(c: Color, emission: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.5
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m
