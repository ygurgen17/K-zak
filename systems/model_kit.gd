class_name ModelKit
extends RefCounted
## Kodla 3B modelleme araçları: PBR malzemeler (albedo + ORM + normal,
## prosedürel dokular), yumuşak temel şekiller (elipsoid, kapsül,
## konik uzuv, torna profili) ve parça yerleştirme. Tüm modeller
## (karakter, hayvanlar, ekipman, çevre) buradan üretilir.

## Malzeme türleri: temel pürüz, pürüz farkı, metal, normal gücü,
## gürültü frekansı, doku ölçeği (y: uzuv boyunca uzama), renk farkı.
const KINDS := {
	"fabric": {"r": 0.85, "rv": 0.1, "m": 0.0, "n": 0.5, "f": 0.09, "uv": Vector3(4, 4, 4), "av": 0.08},
	"fur": {"r": 0.95, "rv": 0.05, "m": 0.0, "n": 1.0, "f": 0.07, "uv": Vector3(3, 0.6, 3), "av": 0.18},
	"skin": {"r": 0.6, "rv": 0.1, "m": 0.0, "n": 0.2, "f": 0.05, "uv": Vector3(2, 2, 2), "av": 0.06},
	"wood": {"r": 0.75, "rv": 0.15, "m": 0.0, "n": 0.8, "f": 0.06, "uv": Vector3(2, 0.3, 2), "av": 0.2},
	"bark": {"r": 0.95, "rv": 0.05, "m": 0.0, "n": 1.3, "f": 0.08, "uv": Vector3(2, 0.5, 2), "av": 0.22},
	"metal": {"r": 0.32, "rv": 0.25, "m": 0.9, "n": 0.3, "f": 0.12, "uv": Vector3(2, 0.2, 2), "av": 0.05},
	"plastic": {"r": 0.4, "rv": 0.08, "m": 0.0, "n": 0.1, "f": 0.05, "uv": Vector3(2, 2, 2), "av": 0.03},
	"rubber": {"r": 0.9, "rv": 0.05, "m": 0.0, "n": 0.3, "f": 0.15, "uv": Vector3(4, 4, 4), "av": 0.04},
	"horn": {"r": 0.5, "rv": 0.15, "m": 0.0, "n": 0.5, "f": 0.06, "uv": Vector3(2, 0.4, 2), "av": 0.12},
	"feather": {"r": 0.85, "rv": 0.1, "m": 0.0, "n": 0.6, "f": 0.08, "uv": Vector3(3, 0.5, 3), "av": 0.15},
	"rock": {"r": 0.9, "rv": 0.1, "m": 0.0, "n": 1.4, "f": 0.04, "uv": Vector3(0.6, 0.6, 0.6), "av": 0.15},
	"leaf": {"r": 0.8, "rv": 0.1, "m": 0.0, "n": 0.6, "f": 0.1, "uv": Vector3(3, 3, 3), "av": 0.12},
	"snow": {"r": 0.7, "rv": 0.1, "m": 0.0, "n": 0.5, "f": 0.05, "uv": Vector3(1, 1, 1), "av": 0.02},
	"eye": {"r": 0.05, "rv": 0.0, "m": 0.0, "n": 0.0, "f": 0.1, "uv": Vector3(1, 1, 1), "av": 0.0},
}

static var _mats := {}
static var _tex := {}
static var _meshes := {}


# ---------------------------------------------------------------- PBR malzeme

## Türüne göre PBR malzeme (önbellekli). Düşük grafikte düz renk.
static func pbr(kind: String, c: Color) -> BaseMaterial3D:
	var g := Profile.graphics
	var key := "%s_%s_%d" % [kind, c.to_html(), g]
	if _mats.has(key):
		return _mats[key]
	var k: Dictionary = KINDS[kind]
	var m: BaseMaterial3D
	if g == 0 or kind == "eye":
		m = StandardMaterial3D.new()
		m.roughness = k["r"]
		m.metallic = k["m"]
	else:
		var om := ORMMaterial3D.new()
		var t: Array = _textures(kind)
		om.orm_texture = t[0]
		om.albedo_texture = t[1]
		om.normal_enabled = k["n"] > 0.0
		om.normal_texture = t[2]
		om.normal_scale = k["n"]
		om.uv1_triplanar = true
		om.uv1_scale = k["uv"]
		om.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m = om
	m.albedo_color = c
	match kind:
		"leaf":
			m.backlight_enabled = g > 0
			m.backlight = Color(0.12, 0.3, 0.12)
		"snow":
			m.backlight_enabled = g > 0
			m.backlight = Color(0.35, 0.5, 0.7)
		"skin":
			m.backlight_enabled = g > 0
			m.backlight = Color(0.5, 0.18, 0.12)
		"fur":
			m.rim_enabled = g > 0
			m.rim = 0.3
			m.rim_tint = 0.6
	_mats[key] = m
	return m


## [ORM, albedo ayrıntısı, normal] dokuları; tür başına bir kez üretilir.
static func _textures(kind: String) -> Array:
	if _tex.has(kind):
		return _tex[kind]
	var k: Dictionary = KINDS[kind]
	var n := FastNoiseLite.new()
	n.seed = kind.hash()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = k["f"]
	n.fractal_octaves = 4
	const S := 128
	var img := n.get_seamless_image(S, S)
	var orm := PackedByteArray()
	var alb := PackedByteArray()
	orm.resize(S * S * 3)
	alb.resize(S * S)
	var r0: float = k["r"]
	var rv: float = k["rv"]
	var metal := int(float(k["m"]) * 255.0)
	var av: float = k["av"]
	for y in S:
		for x in S:
			var v := img.get_pixel(x, y).r
			var i := y * S + x
			orm[i * 3] = int(clampf(1.0 - smoothstep(0.35, 0.05, v) * 0.5, 0.0, 1.0) * 255.0)
			orm[i * 3 + 1] = int(clampf(r0 + (v - 0.5) * rv * 2.0, 0.02, 1.0) * 255.0)
			orm[i * 3 + 2] = metal
			alb[i] = int(clampf(1.0 - av + v * av, 0.0, 1.0) * 255.0)
	var orm_t := ImageTexture.create_from_image(_mipped(Image.create_from_data(S, S, false, Image.FORMAT_RGB8, orm)))
	var alb_t := ImageTexture.create_from_image(_mipped(Image.create_from_data(S, S, false, Image.FORMAT_L8, alb)))
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 5.0
	nt.generate_mipmaps = true
	nt.noise = n
	_tex[kind] = [orm_t, alb_t, nt]
	return _tex[kind]


static func _mipped(img: Image) -> Image:
	img.generate_mipmaps()
	return img


# ---------------------------------------------------------------- Şekiller

## Elipsoid (yarıçaplar). Paylaşılan mesh.
static func ellipsoid(r: Vector3, seg := 14) -> Mesh:
	return _cached("e%s%d" % [r, seg], func() -> Mesh:
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = seg
		m.rings = seg / 2
		return _scaled(m, r))


## Konik uzuv: y ekseninde, tepesi 0'da, -length'e uzanır; uçları yuvarlak.
static func limb(r_top: float, r_bottom: float, length: float, seg := 10) -> Mesh:
	var prof := PackedVector2Array()
	var steps := 4
	for i in steps + 1:
		var a := PI * 0.5 * i / steps
		prof.append(Vector2(r_top * sin(a), r_top * cos(a)))
	for i in steps + 1:
		var a := PI * 0.5 * i / steps
		prof.append(Vector2(r_bottom * cos(a), -length - r_bottom * sin(a)))
	return lathe(prof, seg)


## Torna: (yarıçap, y) profilini y ekseni etrafında döndürür.
static func lathe(profile: PackedVector2Array, seg := 14) -> Mesh:
	return _cached("l%s%d" % [profile, seg], func() -> Mesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := profile.size()
		for i in n - 1:
			var a := profile[i]
			var b := profile[i + 1]
			for s in seg:
				var t0 := TAU * s / seg
				var t1 := TAU * (s + 1) / seg
				var p00 := Vector3(a.x * cos(t0), a.y, a.x * sin(t0))
				var p01 := Vector3(a.x * cos(t1), a.y, a.x * sin(t1))
				var p10 := Vector3(b.x * cos(t0), b.y, b.x * sin(t0))
				var p11 := Vector3(b.x * cos(t1), b.y, b.x * sin(t1))
				st.add_vertex(p00)
				st.add_vertex(p01)
				st.add_vertex(p10)
				st.add_vertex(p10)
				st.add_vertex(p01)
				st.add_vertex(p11)
		st.index()
		st.generate_normals()
		return st.commit())


## Kutu (yuvarlatılmamış ayrıntılar için).
static func box(size: Vector3) -> Mesh:
	return _cached("b%s" % size, func() -> Mesh:
		var m := BoxMesh.new()
		m.size = size
		return m)


## Pürüzlü kaya: gürültüyle bozulmuş küre.
static func rock(seed: int) -> Mesh:
	return _cached("r%d" % seed, func() -> Mesh:
		var n := FastNoiseLite.new()
		n.seed = seed
		n.frequency = 1.6
		var sm := SphereMesh.new()
		sm.radial_segments = 12
		sm.rings = 7
		var arr := sm.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var p := v[i]
			v[i] = p * (1.0 + n.get_noise_3dv(p) * 0.35) * Vector3(1.0, 0.7, 1.0)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in idx:
			st.add_vertex(v[i])
		st.index()
		st.generate_normals()
		return st.commit())


static func _scaled(m: PrimitiveMesh, s: Vector3) -> Mesh:
	var arr := m.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in v.size():
		v[i] *= s
		nn[i] = (nn[i] / s).normalized()
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TANGENT] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


static func _cached(key: String, make: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = make.call()
	return _meshes[key]


# ---------------------------------------------------------------- Yerleştirme

## Parça ekler. detail=true ise uzakta gizlenir (LOD).
static func part(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO, rot := Vector3.ZERO, detail := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	if detail:
		mi.visibility_range_end = 35.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Eklem (pivot) düğümü.
static func joint(parent: Node3D, at: Vector3, name := "") -> Node3D:
	var j := Node3D.new()
	if name != "":
		j.name = name
	j.position = at
	parent.add_child(j)
	return j
