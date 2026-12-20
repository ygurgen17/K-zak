class_name Pickups
extends Node3D
## Pist boyunca toplanabilir eşyalar (besin, ilk yardım, çakmak, odun)
## ve altın sıraları. Üzerinden geçince otomatik alınır.

const PICK_RADIUS := 2.4
const VIEW := 220.0

## Eşyalar arası mesafe aralığı (m).
var spacing := Vector2(32.0, 55.0)
## Kontrol noktasından devam edilirse bunun gerisindeki eşyalar üretilmez.
var min_z := -INF
## true: eşyalar oyuncunun önünde üretilir, gerisinde silinir (sonsuz mod).
var lazy := false
var _pending: Array = []        # [id, x, z]
var _pending_coins: Array = []  # [x, z]
var _pending_buffs: Array = []  # [kind, x, z]
var _pbi := 0
## Güçlendirmeler: {"kind", "node", "base_y"}
var _buffs: Array[Dictionary] = []
const BUFF_RADIUS := 2.8
var _pi := 0
var _pci := 0
var terrain: TerrainGen
var world: World
var player: Player

## Her kayıt: {"id", "node", "base_y"}
var _items: Array[Dictionary] = []
## Altınlar: {"node", "base_y"}
var _coins: Array[Dictionary] = []
var _coin_mesh: CylinderMesh
var _coin_mat: StandardMaterial3D
const COIN_RADIUS := 1.8
var _t := 0.0
var _full_warn := -10.0


func setup(p_terrain: TerrainGen, p_world: World, p_player: Player) -> void:
	terrain = p_terrain
	world = p_world
	player = p_player
	_spawn_all()


func remaining() -> int:
	return _items.size()


func coins_remaining() -> int:
	return _coins.size()


## Test ve hata ayıklama için: ilk altının konumu.
func first_coin_position() -> Vector3:
	return (_coins[0]["node"] as Node3D).position if not _coins.is_empty() else Vector3.ZERO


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
		elif roll < 0.16:
			id = ItemDB.MEDKIT
		elif roll < 0.40:
			id = ItemDB.LIGHTER
		elif roll < 0.55:
			id = ItemDB.WOOD
		var x := terrain.center_x(z) + rng.randf_range(-30.0, 30.0) * TerrainGen.spread
		if z > min_z:
			_pending.append([id, x, z])
		n += 1
		z += rng.randf_range(spacing.x, spacing.y)
	_spawn_coins(rng)
	_plan_buffs(rng)
	_materialize(INF if not lazy else 300.0)


## Altın sıraları: 4–6 altın, pistte hafif kavisli çizgiler.
func _spawn_coins(rng: RandomNumberGenerator) -> void:
	_coin_mesh = CylinderMesh.new()
	_coin_mesh.top_radius = 0.32
	_coin_mesh.bottom_radius = 0.32
	_coin_mesh.height = 0.07
	_coin_mesh.radial_segments = 14
	_coin_mat = StandardMaterial3D.new()
	_coin_mat.albedo_color = Color(1.0, 0.8, 0.2)
	_coin_mat.metallic = 0.8
	_coin_mat.roughness = 0.3
	_coin_mat.emission_enabled = true
	_coin_mat.emission = Color(1.0, 0.7, 0.1)
	_coin_mat.emission_energy_multiplier = 0.35
	var z := 40.0
	while z < TerrainGen.LENGTH - 20.0:
		var x0 := terrain.center_x(z) + rng.randf_range(-28.0, 28.0) * TerrainGen.spread
		var drift := rng.randf_range(-0.35, 0.35)
		for k in rng.randi_range(4, 6):
			var cz := z + k * 3.2
			var cx := x0 + drift * k * 3.2
			if TerrainGen.journey:
				cx = terrain.center_x(cz) + (x0 - terrain.center_x(z)) + drift * k * 1.0
			if cz < min_z or terrain.near_kicker(cx, cz):
				continue
			_pending_coins.append([cx, cz])
		z += rng.randf_range(24.0, 42.0)
	# Yol ayrımlarında riskli tarafa (+x) yoğun altın
	for f in terrain.forks:
		var fz := f.x + 10.0
		while fz < f.y - 10.0:
			for k in 4:
				_pending_coins.append([terrain.center_x(fz) + 18.0 + k * 1.5, fz + k * 2.0])
			fz += 14.0
	_pending_coins.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])


## Önündeki eşyaları üret (tembel modda yalnızca yakındakiler).
func _materialize(up_to_z: float) -> void:
	while _pi < _pending.size() and float(_pending[_pi][2]) < up_to_z:
		var e: Array = _pending[_pi]
		_spawn(e[0], _free_spot(e[1], e[2]), e[2])
		_pi += 1
	while _pbi < _pending_buffs.size() and float(_pending_buffs[_pbi][2]) < up_to_z:
		var b: Array = _pending_buffs[_pbi]
		_spawn_buff(b[0], _free_spot(b[1], b[2]), b[2])
		_pbi += 1
	while _pci < _pending_coins.size() and float(_pending_coins[_pci][1]) < up_to_z:
		var c: Array = _pending_coins[_pci]
		if not _blocked(c[0], c[1], 1.5):
			_spawn_coin(c[0], c[1])
		_pci += 1


func _blocked(x: float, z: float, margin: float) -> bool:
	for o in world.obstacles_near(z):
		if Vector2(o.x - x, o.y - z).length() < o.z + margin:
			return true
	return false


func _spawn_coin(x: float, z: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _coin_mesh
	mi.material_override = _coin_mat
	mi.rotation.x = PI * 0.5
	mi.visibility_range_end = 160.0
	var root := Node3D.new()
	var y := terrain.height(x, z) + 0.9
	root.position = Vector3(x, y, z)
	root.add_child(mi)
	add_child(root)
	_coins.append({"node": root, "base_y": y})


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


## Hayvandan düşen eşya (et vb.).
func spawn_drop(id: String, at: Vector3) -> void:
	_spawn(id, at.x, at.z)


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
		ItemDB.MEAT:
			var mb := BoxMesh.new()
			mb.size = Vector3(0.5, 0.25, 0.35)
			return mb
		ItemDB.WOOD:
			var w := CylinderMesh.new()
			w.top_radius = 0.16
			w.bottom_radius = 0.16
			w.height = 0.8
			w.radial_segments = 7
			return w
		_:
			var l := BoxMesh.new()
			l.size = Vector3(0.2, 0.5, 0.1)
			return l


func _physics_process(delta: float) -> void:
	_t += delta
	if player == null:
		return
	var p := player.physics.pos
	if lazy:
		_materialize(p.z + 260.0)
	for i in range(_items.size() - 1, -1, -1):
		var it: Dictionary = _items[i]
		var node: Node3D = it["node"]
		if lazy and node.position.z < p.z - 80.0:
			node.queue_free()
			_items.remove_at(i)
			continue
		if absf(node.position.z - p.z) > VIEW:
			continue
		node.rotation.y = _t * 2.0
		node.position.y = it["base_y"] + sin(_t * 3.0 + i) * 0.15
		var d := Vector2(node.position.x - p.x, node.position.z - p.z).length()
		if d < PICK_RADIUS and absf(node.position.y - p.y) < 3.0:
			if not Profile.can_carry(it["id"]):
				if _t - _full_warn > 3.0:
					_full_warn = _t
					EventBus.message.emit("Çanta dolu!")
				continue
			player.inventory.add(it["id"])
			EventBus.item_picked.emit(it["id"], 1)
			node.queue_free()
			_items.remove_at(i)

	for i in range(_buffs.size() - 1, -1, -1):
		var bf: Dictionary = _buffs[i]
		var bn: Node3D = bf["node"]
		if lazy and bn.position.z < p.z - 60.0:
			bn.queue_free()
			_buffs.remove_at(i)
			continue
		if absf(bn.position.z - p.z) > VIEW:
			continue
		bn.rotation.y = _t * 2.5
		bn.position.y = bf["base_y"] + sin(_t * 2.5 + i) * 0.25
		var bd := Vector2(bn.position.x - p.x, bn.position.z - p.z).length()
		if bd < BUFF_RADIUS and absf(bn.position.y - p.y) < 4.0:
			player.add_buff(bf["kind"])
			bn.queue_free()
			_buffs.remove_at(i)

	for i in range(_coins.size() - 1, -1, -1):
		var c: Dictionary = _coins[i]
		var cn: Node3D = c["node"]
		if lazy and cn.position.z < p.z - 60.0:
			cn.queue_free()
			_coins.remove_at(i)
			continue
		if absf(cn.position.z - p.z) > 160.0:
			continue
		cn.rotation.y = _t * 3.0 + i
		var cd := Vector2(cn.position.x - p.x, cn.position.z - p.z).length()
		var magnet := player.has_buff("magnet")
		if magnet and cd < 9.0:
			cn.position = cn.position.move_toward(p + Vector3(0, 0.9, 0), 30.0 * delta)
			cd = Vector2(cn.position.x - p.x, cn.position.z - p.z).length()
		if cd < COIN_RADIUS and absf(cn.position.y - p.y) < (2.8 if not magnet else 6.0):
			var amt := 2 if player.has_buff("gold2") else 1
			Profile.add_gold(amt)
			EventBus.gold_picked.emit(amt)
			cn.queue_free()
			_coins.remove_at(i)


static func _mat(c: Color, emission: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.5
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m



func buffs_remaining() -> int:
	return _buffs.size() + _pending_buffs.size() - _pbi


## Test için: ilk güçlendirmenin konumu.
func first_buff_position() -> Vector3:
	return (_buffs[0]["node"] as Node3D).position if not _buffs.is_empty() else Vector3.ZERO


## Güçlendirmeler: her 150–230 m'de bir, pist üzerinde.
func _plan_buffs(rng: RandomNumberGenerator) -> void:
	var kinds := Buffs.ids()
	var z := 90.0
	while z < TerrainGen.LENGTH - 40.0:
		var x := terrain.center_x(z) + rng.randf_range(-18.0, 18.0) * maxf(TerrainGen.spread, 0.35)
		if z > min_z:
			_pending_buffs.append([kinds[rng.randi() % kinds.size()], x, z])
		z += rng.randf_range(150.0, 230.0)


func _spawn_buff(kind: String, x: float, z: float) -> void:
	var col: Color = Buffs.KINDS[kind]["color"]
	var root := Node3D.new()
	var y := terrain.height(x, z) + 1.4
	root.position = Vector3(x, y, z)
	var gem := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	gem.mesh = sm
	gem.scale = Vector3(1.0, 1.4, 1.0)
	gem.material_override = _mat(col, 1.4)
	root.add_child(gem)
	var lbl := Label3D.new()
	lbl.text = Buffs.KINDS[kind]["short"]
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 64
	lbl.pixel_size = 0.008
	lbl.outline_size = 12
	lbl.modulate = col
	lbl.position.y = 1.2
	lbl.no_depth_test = false
	root.add_child(lbl)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.75
	tm.outer_radius = 0.9
	tm.rings = 16
	tm.ring_segments = 6
	ring.mesh = tm
	ring.rotation.x = PI * 0.5
	ring.material_override = _mat(col, 0.8)
	root.add_child(ring)
	for c in root.get_children():
		(c as GeometryInstance3D).visibility_range_end = VIEW
	add_child(root)
	_buffs.append({"kind": kind, "node": root, "base_y": y})
