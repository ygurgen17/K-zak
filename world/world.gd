class_name World
extends Node3D
## Dağı parça parça (chunk) üretir: arazi mesh'i, ağaçlar, kayalar,
## rampa işaretleri, başlangıç ve bitiş noktaları.
## Engellerin çarpışma verisini fizik sistemine sunar.

const CHUNK_LEN := 60.0
const CELL := 2.5
const X_SPAN := 215.0
## Görüş mesafeleri (grafik ayarına göre değişir).
static var TERRAIN_VIEW := 520.0
static var PROP_VIEW := 360.0

var terrain: TerrainGen
var chunk_count := 0
## Bölüme göre orman yoğunluğu ayarı (+ daha sık ağaç).
var forest_bias := 0.0
## Bölüm ayarları (yolculukta devrik ağaç aralığı, kayalık vb.)
var level := {}
## Devrik ağaçlar: x, z, yarı uzunluk, yön (rad)
var logs: Array[Vector4] = []
var lake: FrozenLake
## Dağ kulübeleri (kontrol noktaları), z sırasıyla.
var cabins: Array[Cabin] = []
var _cabin_spots: Array[Vector3] = []
## Sonsuz mod: parçalar oyuncunun önünde üretilir, arkada silinir.
var streaming := false
var _built := 0
var _cabins_built := 0
var _chunk_nodes := {}
var _cur_chunk := -1

var _first_z := 0.0
var _obstacles: Array = []  # chunk başına Array[Vector4]
var _trees: Array = []  # chunk başına Array[Vector2] (ağaç x, z)
var _terrain_mat: Material
var _tree_mesh: ArrayMesh
var _rock_mesh: Mesh

const SNOW := Color(0.88, 0.91, 0.97)
const SNOW_SHADE := Color(0.72, 0.79, 0.92)
const ROCK := Color(0.42, 0.43, 0.47)
const ICE := Color(0.55, 0.75, 0.95)
const POWDER := Color(1.0, 1.0, 1.0)


## Tüm dağı üretir. İlerleme 0..1 olarak bildirilir.
func generate_all(progress: Callable) -> void:
	_make_shared_resources()
	_first_z = TerrainGen.START_Z
	var z_end := TerrainGen.LENGTH + TerrainGen.RUNOUT
	chunk_count = ceili((z_end - _first_z) / CHUNK_LEN)
	_obstacles.resize(chunk_count)
	_trees.resize(chunk_count)
	_plan_cabins()
	var upfront := mini(chunk_count, 16) if streaming else chunk_count
	for i in upfront:
		_build_chunk(i)
		progress.call(float(i + 1) / upfront)
		if i % 2 == 1:
			await get_tree().process_frame
	_built = upfront
	_build_landmarks()
	_build_cabins()
	_build_forks_and_caves()


## Yol ayrımı tabelaları ve mağaralar.
var _forks_built := 0
var _caves_built := 0


func _build_forks_and_caves() -> void:
	while _forks_built < terrain.forks.size():
		var f := terrain.forks[_forks_built]
		if chunk_index(f.x) >= _built:
			break
		_forks_built += 1
		var cx := terrain.center_x(f.x - 25.0)
		_add_label("◀ RİSKLİ: altın + rampa     GÜVENLİ ▶", Vector3(cx, terrain.height(cx, f.x - 25.0) + 5.0, f.x - 25.0), Color(1, 0.9, 0.5), 64)
	while _caves_built < terrain.caves.size():
		var c := terrain.caves[_caves_built]
		if chunk_index(c.y) >= _built:
			break
		_caves_built += 1
		var cave := Cave.new()
		cave.side = c.z
		add_child(cave)
		cave.global_position = Vector3(c.x, terrain.height(c.x, c.y), c.y)
		_obstacles[chunk_index(c.y)].append(Vector4(c.x + c.z * 3.0, c.y, 2.0, cave.global_position.y + 4.0))


## Sonsuz mod: oyuncunun önünü üret, gerisini sil (kare başına en fazla 1 parça).
func stream(z: float) -> void:
	if not streaming:
		return
	var need := mini(chunk_count, chunk_index(z + 520.0) + 1)
	if _built < need:
		_build_chunk(_built)
		_built += 1
		_build_cabins()
		_build_forks_and_caves()
	var behind := chunk_index(z - 180.0)
	for i in _chunk_nodes.keys():
		if i < behind:
			for n: Node in _chunk_nodes[i]:
				if is_instance_valid(n):
					n.queue_free()
			_chunk_nodes.erase(i)
			_obstacles[i] = [] as Array[Vector4]
			_trees[i] = [] as Array[Vector2]


## Grafik ayarı: mevcut parçaların görüş mesafesini günceller.
func set_view(terrain_view: float, prop_view: float) -> void:
	TERRAIN_VIEW = terrain_view
	PROP_VIEW = prop_view
	for c in get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).visibility_range_end = terrain_view if c.name.begins_with("Terrain") else prop_view


## Grafik ayarı değişince malzemeleri yeniler (parçalar ve ağaçlar ortak malzeme kullanır).
func set_graphics(g: int) -> void:
	_make_shared_resources()
	if lake:
		lake.set_reflection(g == 2)
	for c in get_children():
		if c.name.begins_with("Terrain"):
			(c as MeshInstance3D).material_override = _terrain_mat
		elif c is MultiMeshInstance3D:
			var mm := (c as MultiMeshInstance3D).multimesh
			mm.mesh = _rock_mesh if c.name.begins_with("Rocks") else _tree_mesh


func _own(i: int, n: Node) -> void:
	if n == null or i < 0:
		return
	if not _chunk_nodes.has(i):
		_chunk_nodes[i] = []
	_chunk_nodes[i].append(n)


## Kulübe yerleri: pistin kenarında, sırayla sağda / solda.
func _plan_cabins() -> void:
	var zs: Array[float] = [650.0, 1300.0, 1950.0]
	if TerrainGen.journey:
		zs.clear()
		for c in terrain.camps:
			zs.append(c)
	if streaming:
		zs.clear()
		var cz := 650.0
		while cz < TerrainGen.LENGTH - 100.0:
			zs.append(cz)
			cz += 650.0
	for i in zs.size():
		var z: float = zs[i]
		var side := 1.0 if i % 2 == 0 else -1.0
		var x := terrain.center_x(z) + side * (17.0 if TerrainGen.journey else 22.0)
		_cabin_spots.append(Vector3(x, 0.0, z))


func _build_cabins() -> void:
	for i in range(_cabins_built, _cabin_spots.size()):
		var spot := _cabin_spots[i]
		if chunk_index(spot.z) >= _built:
			break
		_cabins_built = i + 1
		# Eğimde havada kalmasın: ayak izinin en yüksek noktasına oturt.
		var top := -INF
		for dx in [-2.5, 2.5]:
			for dz in [-3.0, 3.0]:
				top = maxf(top, terrain.height(spot.x + dx, spot.z + dz))
		var c := Cabin.new()
		c.index = i
		c.position = Vector3(spot.x, top, spot.z)
		add_child(c)
		cabins.append(c)
		var ci := chunk_index(spot.z)
		_obstacles[ci].append(Vector4(spot.x, spot.z, 3.4, top + 5.0))


func _near_cabin(x: float, z: float) -> bool:
	for s in _cabin_spots:
		if Vector2(s.x - x, s.z - z).length() < 11.0:
			return true
	return false


func chunk_index(z: float) -> int:
	return clampi(int(floor((z - _first_z) / CHUNK_LEN)), 0, chunk_count - 1)


## Oyuncunun yakınındaki engeller (bulunduğu ve komşu parçalar).
## Sonradan eklenen engel (düşen kaya vb.)
func add_obstacle(o: Vector4) -> void:
	_obstacles[chunk_index(o.y)].append(o)


func obstacles_near(z: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if chunk_count == 0:
		return out
	var c := chunk_index(z)
	for i in range(maxi(0, c - 1), mini(chunk_count, c + 2)):
		out.append_array(_obstacles[i])
	return out


## Verilen noktaya en yakın ağacın yatay mesafesi (yakında yoksa INF).
func nearest_tree_distance(at: Vector3) -> float:
	var best := INF
	if chunk_count == 0:
		return best
	var c := chunk_index(at.z)
	var p := Vector2(at.x, at.z)
	for i in range(maxi(0, c - 1), mini(chunk_count, c + 2)):
		for t: Vector2 in _trees[i]:
			best = minf(best, p.distance_to(t))
	return best


func _make_shared_resources() -> void:
	var g := Profile.graphics
	_terrain_mat = GraphicsFX.terrain_material(g)
	var trunk_mat := GraphicsFX.prop_material("bark", Color(0.30, 0.20, 0.13), g)
	var leaf_mat := GraphicsFX.prop_material("leaf", Color(0.10, 0.24, 0.17), g)
	var snow_mat := GraphicsFX.prop_material("snow", Color(0.92, 0.95, 1.0), g)

	_tree_mesh = ArrayMesh.new()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.14
	trunk.bottom_radius = 0.2
	trunk.height = 1.4
	trunk.radial_segments = 6
	trunk.rings = 1
	_add_parts(_tree_mesh, [[trunk, Transform3D(Basis(), Vector3(0, 0.7, 0))]], trunk_mat)

	var parts_leaf: Array = []
	var parts_snow: Array = []
	var tiers := [[1.6, 2.4, 2.1], [1.2, 2.0, 3.3], [0.8, 1.6, 4.4]]
	for t: Array in tiers:
		var cone := _cone(t[0], t[1])
		parts_leaf.append([cone, Transform3D(Basis(), Vector3(0, t[2], 0))])
		var cap := _cone(t[0] * 0.55, t[1] * 0.42)
		parts_snow.append([cap, Transform3D(Basis(), Vector3(0, t[2] + t[1] * 0.32, 0))])
	_add_parts(_tree_mesh, parts_leaf, leaf_mat)
	_add_parts(_tree_mesh, parts_snow, snow_mat)

	var rock := SphereMesh.new()
	rock.radius = 1.0
	rock.height = 2.0
	rock.radial_segments = 7
	rock.rings = 4
	rock.material = GraphicsFX.prop_material("rock", Color(0.40, 0.41, 0.45), g)
	_rock_mesh = rock


func _build_chunk(i: int) -> void:
	var zs := _first_z + i * CHUNK_LEN
	var zmid := zs + CHUNK_LEN * 0.5
	var cx := terrain.center_x(zmid)
	var origin := Vector3(cx, terrain.base_y(zmid), zmid)

	var nx := int(2.0 * X_SPAN / CELL) + 1
	var nz := int(CHUNK_LEN / CELL) + 1
	# Normaller için kenarlardan bir hücre fazla yükseklik hesaplanır.
	var gw := nx + 2
	var gh := nz + 2
	var hgrid := PackedFloat32Array()
	hgrid.resize(gw * gh)
	for gz in gh:
		var z := zs + (gz - 1) * CELL
		for gx in gw:
			var x := cx - X_SPAN + (gx - 1) * CELL
			hgrid[gz * gw + gx] = terrain.height(x, z)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	cols.resize(nx * nz)
	uvs.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var gi := (iz + 1) * gw + (ix + 1)
			var x := cx - X_SPAN + ix * CELL
			var z := zs + iz * CELL
			var h := hgrid[gi]
			var n := Vector3(hgrid[gi - 1] - hgrid[gi + 1], 2.0 * CELL, hgrid[gi - gw] - hgrid[gi + gw]).normalized()
			var vi := iz * nx + ix
			verts[vi] = Vector3(x, h, z) - origin
			norms[vi] = n
			var steep := 1.0 - n.y
			# Hafif mavi-gri dalgalanma karın dokusunu ve eğimi okunur kılar.
			var tint := terrain.forest(x * 3.0, z * 3.0)
			var c := SNOW.lerp(SNOW_SHADE, clampf(steep * 3.5 + (tint - 0.5) * 0.35, 0.0, 1.0))
			match terrain.surface(x, z):
				TerrainGen.SURF_ICE:
					c = c.lerp(ICE, 0.75)
					uvs[vi] = Vector2(1.0, 0.0)
				TerrainGen.SURF_POWDER:
					c = c.lerp(POWDER, 0.8)
					uvs[vi] = Vector2(0.0, 1.0)
			c = c.lerp(ROCK, smoothstep(0.38, 0.6, steep))
			# Köşe AO: çukur ve duvar dipleri komşulardan alçaksa gölgelenir
			var dip := (hgrid[gi - 1] + hgrid[gi + 1] + hgrid[gi - gw] + hgrid[gi + gw]) * 0.25 - h
			c.a = clampf(1.0 - maxf(dip, 0.0) * 0.6 - steep * 0.25, 0.45, 1.0)
			cols[vi] = c

	var idx := PackedInt32Array()
	idx.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for iz in nz - 1:
		for ix in nx - 1:
			var a := iz * nx + ix
			var b := a + 1
			var c2 := a + nx
			var d := c2 + 1
			idx[k] = a; idx[k + 1] = b; idx[k + 2] = c2
			idx[k + 3] = b; idx[k + 4] = d; idx[k + 5] = c2
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mi := MeshInstance3D.new()
	mi.name = "Terrain_%d" % i
	mi.mesh = mesh
	mi.material_override = _terrain_mat
	mi.position = origin
	mi.visibility_range_end = TERRAIN_VIEW
	add_child(mi)
	_own(i, mi)

	_build_props(i, zs, origin)
	if streaming:
		_kicker_flags(zs, zs + CHUNK_LEN, i)


func _build_props(i: int, zs: float, origin: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.seed_value * 1000 + i
	var obstacles: Array[Vector4] = []
	var trees: Array[Transform3D] = []
	var tree_pos: Array[Vector2] = []
	var rocks: Array[Transform3D] = []

	for n in 170:
		var z := zs + rng.randf() * CHUNK_LEN
		var lx := rng.randf_range(-TerrainGen.HALF_WIDTH + 4.0, TerrainGen.HALF_WIDTH - 4.0)
		var roll_p := rng.randf()
		var roll_kind := rng.randf()
		var s1 := rng.randf()
		var s2 := rng.randf()
		var yaw := rng.randf() * TAU
		if z < 40.0 or z > TerrainGen.LENGTH + 15.0:
			continue
		var x := terrain.center_x(z) + lx
		if terrain.near_kicker(x, z) or _near_cabin(x, z):
			continue
		var p := clampf(terrain.forest(x, z) * 1.35 + absf(lx) / 150.0 - 0.45 + forest_bias, 0.0, 0.95)
		if TerrainGen.journey:
			if absf(lx) < TerrainGen.road - 1.0:
				# Yolda seyrek engel; başlangıç ve kamp açık
				if z < 60.0 or terrain.near_camp(z) or z > TerrainGen.LENGTH - 40.0:
					continue
				p = 0.035
				if level.get("rocky", false):
					roll_kind = maxf(roll_kind, 0.85)
			elif absf(lx) < TerrainGen.road + 3.0:
				continue  # Yol kenarı açık kalsın
			else:
				p = clampf(0.75 + forest_bias - (absf(lx) - TerrainGen.road) / 140.0, 0.1, 0.95)
				if level.get("rocky", false) and roll_kind > 0.5:
					roll_kind = 0.9
		if terrain.in_fork(z):
			if absf(lx) < 9.0:
				continue  # Sırtın üstü açık
			p = clampf(p + (0.3 if lx > 0.0 else -0.35), 0.0, 0.95)
		if roll_p > p:
			continue
		var y := terrain.height(x, z)
		if roll_kind < 0.82:
			var h := lerpf(5.0, 10.5, s1)
			var sc := h / 5.6
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
			trees.append(Transform3D(b, Vector3(x, y - 0.2, z) - origin))
			obstacles.append(Vector4(x, z, 0.3 + sc * 0.12, y + h))
			tree_pos.append(Vector2(x, z))
		else:
			var s := lerpf(0.8, 2.3, s1)
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(s * 1.25, s * (0.6 + s2 * 0.4), s))
			rocks.append(Transform3D(b, Vector3(x, y - 0.25 * s, z) - origin))
			obstacles.append(Vector4(x, z, s * 1.05, y + s * 0.7))

	_obstacles[i] = obstacles
	_trees[i] = tree_pos
	_own(i, _add_multimesh(_tree_mesh, trees, origin, "Trees_%d" % i))
	_own(i, _add_multimesh(_rock_mesh, rocks, origin, "Rocks_%d" % i))


func _add_multimesh(mesh: Mesh, xforms: Array[Transform3D], origin: Vector3, node_name: String) -> Node:
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for j in xforms.size():
		mm.set_instance_transform(j, xforms[j])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.position = origin
	mmi.visibility_range_end = PROP_VIEW
	add_child(mmi)
	return mmi


func _build_landmarks() -> void:
	# Başlangıç tabelası
	var start_z := 6.0
	var sx := terrain.center_x(start_z)
	_add_label("YOLCULUK\nKöye %d m" % int(TerrainGen.LENGTH) if TerrainGen.journey else "KIZAK\nZirve", Vector3(sx - 9.0, terrain.height(sx - 9.0, start_z) + 4.0, start_z), Color(1, 1, 1))
	if TerrainGen.journey:
		_build_turn_signs()
		_build_logs()

	if streaming:
		return  # Sonsuz modda bitiş kapısı ve önceden rampa direkleri yok
	# Bitiş kapısı
	var fz := TerrainGen.LENGTH
	var fx := terrain.center_x(fz)
	var red := _flat_mat(Color(0.85, 0.12, 0.1))
	for side in [-1.0, 1.0]:
		var px: float = fx + side * 28.0
		var pole := CylinderMesh.new()
		pole.top_radius = 0.25
		pole.bottom_radius = 0.25
		pole.height = 9.0
		pole.material = red
		var pm := MeshInstance3D.new()
		pm.mesh = pole
		pm.position = Vector3(px, terrain.height(px, fz) + 4.5, fz)
		add_child(pm)
	var banner := BoxMesh.new()
	banner.size = Vector3(56.0, 2.2, 0.3)
	banner.material = red
	var bm := MeshInstance3D.new()
	bm.mesh = banner
	bm.position = Vector3(fx, terrain.height(fx, fz) + 8.5, fz)
	add_child(bm)
	_add_label("KÖY" if TerrainGen.journey else "BİTİŞ", bm.position + Vector3(0, 0, -0.4), Color(1, 1, 1), 120)
	if TerrainGen.journey:
		_build_village(fz)
	_build_lake(fz)

	_kicker_flags(-INF, INF, -1)


## Rampa işaret direkleri (görsel rehber). owner >= 0: parçaya ait.
func _kicker_flags(z0: float, z1: float, owner: int) -> void:
	var orange := _flat_mat(Color(1.0, 0.5, 0.05))
	for k in terrain.kickers:
		if k.y < z0 or k.y >= z1:
			continue
		for side in [-1.0, 1.0]:
			var x: float = k.x + side * (k.w + 0.8)
			var flag := CylinderMesh.new()
			flag.top_radius = 0.06
			flag.bottom_radius = 0.06
			flag.height = 2.2
			flag.material = orange
			var fm := MeshInstance3D.new()
			fm.mesh = flag
			fm.position = Vector3(x, terrain.height(x, k.y) + 1.1, k.y)
			fm.visibility_range_end = PROP_VIEW
			add_child(fm)
			_own(owner, fm)


func _add_label(text: String, at: Vector3, color: Color, size := 96) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.modulate = color
	l.outline_size = 18
	l.outline_modulate = Color(0.1, 0.12, 0.2)
	l.position = at
	l.rotation.y = PI  # Kameraya (−Z yönüne) baksın
	add_child(l)


static func _cone(radius: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = radius
	c.height = h
	c.radial_segments = 7
	c.rings = 1
	return c


static func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


static func _add_parts(target: ArrayMesh, parts: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	for part: Array in parts:
		st.append_from(part[0], 0, part[1])
	st.commit(target)
	target.surface_set_material(target.get_surface_count() - 1, mat)


# ---------------------------------------------------------------- Yolculuk

## Dönemeç tabelaları: keskin virajdan önce yön oku; çok keskinse kırmızı.
func _build_turn_signs() -> void:
	var z := 80.0
	while z < TerrainGen.LENGTH - 60.0:
		var turn := terrain.turn_ahead(z + 40.0)
		if absf(turn) > 0.3:
			var sharp := absf(turn) > 0.55
			# +x ekranda sol tarafta görünür
			var left := turn > 0.0
			var arrow := ("◀◀◀" if sharp else "◀◀") if left else ("▶▶▶" if sharp else "▶▶")
			var side := -1.0 if left else 1.0
			var sx := terrain.center_x(z) + side * (TerrainGen.road + 1.5)
			var col := Color(1.0, 0.3, 0.25) if sharp else Color(1.0, 0.85, 0.3)
			_add_sign(Vector3(sx, terrain.height(sx, z), z), arrow + ("\nYAVAŞ" if sharp else ""), col)
			z += 110.0
		else:
			z += 20.0


func _add_sign(at: Vector3, text: String, col: Color) -> void:
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.08
	pm.bottom_radius = 0.08
	pm.height = 2.6
	pm.material = _flat_mat(Color(0.35, 0.25, 0.15))
	post.mesh = pm
	post.position = at + Vector3(0, 1.3, 0)
	add_child(post)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 1.2, 0.12)
	bm.material = _flat_mat(Color(0.12, 0.12, 0.16))
	board.mesh = bm
	board.position = at + Vector3(0, 2.8, 0)
	add_child(board)
	_add_label(text, at + Vector3(0, 2.8, -0.1), col, 72)


## Devrik ağaçlar yolu yarıya kadar kapatır: kenardan dolan ya da üstünden zıpla.
func _build_logs() -> void:
	var spacing: float = level.get("logs", 0.0)
	if spacing <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.seed_value * 77 + 3
	var mat := _flat_mat(Color(0.33, 0.22, 0.13))
	var z := 160.0
	while z < TerrainGen.LENGTH - 80.0:
		if terrain.near_camp(z) or terrain.near_kicker(terrain.center_x(z), z):
			z += 40.0
			continue
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var half := TerrainGen.road * rng.randf_range(0.45, 0.6)
		var cx := terrain.center_x(z) + side * (TerrainGen.road - half + 1.0)
		var yaw := atan(terrain._center_slope(z)) + rng.randf_range(-0.2, 0.2)
		_add_log(cx, z, half, yaw, mat)
		z += spacing * rng.randf_range(0.7, 1.3)


func _add_log(cx: float, z: float, half: float, yaw: float, mat: Material) -> void:
	logs.append(Vector4(cx, z, half, yaw))
	var dir := Vector3(cos(yaw), 0.0, -sin(yaw))
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 0.5
	cyl.height = half * 2.0
	cyl.radial_segments = 8
	cyl.material = mat
	var m := MeshInstance3D.new()
	m.mesh = cyl
	m.position = Vector3(cx, terrain.height(cx, z) + 0.45, z)
	m.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, PI * 0.5)
	add_child(m)
	# Çarpışma: kütük boyunca alçak engeller (üstünden zıplanabilir)
	var n := int(ceil(half / 0.8))
	for k in range(-n, n + 1):
		var p := Vector3(cx, 0, z) + dir * (float(k) / n * half)
		var ci := chunk_index(p.z)
		_obstacles[ci].append(Vector4(p.x, p.z, 0.55, terrain.height(p.x, p.z) + 0.9))


## Köy: birkaç ev ve ışık.
func _build_village(fz: float) -> void:
	var wall := _flat_mat(Color(0.55, 0.36, 0.22))
	var roof := _flat_mat(Color(0.6, 0.15, 0.12))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 8:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := fz + 40.0 + i * 18.0
		var x := terrain.center_x(z) + side * rng.randf_range(18.0, 30.0)
		var y := terrain.height(x, z)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(7.0, 4.5, 6.0)
		bm.material = wall
		body.mesh = bm
		body.position = Vector3(x, y + 2.0, z)
		add_child(body)
		var r := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(8.0, 3.0, 6.6)
		pm.material = roof
		r.mesh = pm
		r.position = Vector3(x, y + 5.7, z)
		add_child(r)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.75, 0.4)
		light.omni_range = 9.0
		light.light_energy = 1.5
		light.position = Vector3(x - side * 3.8, y + 2.0, z)
		add_child(light)


## Bitişin yanında donmuş göl; kıyıyı arazinin kendisi oluşturur.
func _build_lake(fz: float) -> void:
	var l := terrain.lake
	lake = FrozenLake.new()
	lake.name = "Lake"
	add_child(lake)
	lake.position = Vector3(l.x, terrain.lake_level - 0.1, l.y)
	lake.build(Vector2(l.z, l.w) * 2.2)
