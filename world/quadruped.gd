class_name Quadruped
extends Node3D
## Dört ayaklı hayvan modeli ve IK yürüyüşü: her ayak araziye basar,
## çapraz çiftler sırayla adım atar (tavşan zıplar), gövde eğime göre
## eğilir, baş hedefe döner. Kuş (kartal) da buradan kurulur.

const SPECS := {
	"wolf": {"fur": Color(0.46, 0.46, 0.5), "dark": Color(0.26, 0.26, 0.29), "light": Color(0.78, 0.78, 0.8),
		"body": Vector3(0.2, 0.2, 0.52), "leg": 0.58, "neck": 0.22, "head": Vector3(0.11, 0.11, 0.13), "snout": 0.15,
		"ears": "pointy", "tail": "bushy"},
	"dog": {"fur": Color(0.55, 0.36, 0.2), "dark": Color(0.14, 0.1, 0.07), "light": Color(0.92, 0.85, 0.75),
		"body": Vector3(0.17, 0.17, 0.42), "leg": 0.48, "neck": 0.18, "head": Vector3(0.1, 0.1, 0.12), "snout": 0.12,
		"ears": "floppy", "tail": "thin"},
	"bear": {"fur": Color(0.28, 0.19, 0.12), "dark": Color(0.15, 0.1, 0.07), "light": Color(0.4, 0.3, 0.2),
		"body": Vector3(0.42, 0.42, 0.8), "leg": 0.62, "neck": 0.2, "head": Vector3(0.2, 0.19, 0.22), "snout": 0.15,
		"ears": "round", "tail": "stub", "hump": true, "thick": 1.7},
	"boar": {"fur": Color(0.25, 0.18, 0.13), "dark": Color(0.12, 0.09, 0.07), "light": Color(0.35, 0.27, 0.2),
		"body": Vector3(0.24, 0.26, 0.5), "leg": 0.36, "neck": 0.1, "head": Vector3(0.14, 0.15, 0.2), "snout": 0.16,
		"ears": "pointy", "tail": "thin", "tusks": true, "hump": true, "thick": 1.3},
	"deer": {"fur": Color(0.5, 0.33, 0.2), "dark": Color(0.3, 0.2, 0.12), "light": Color(0.92, 0.88, 0.8),
		"body": Vector3(0.22, 0.24, 0.6), "leg": 0.95, "neck": 0.45, "head": Vector3(0.1, 0.1, 0.15), "snout": 0.14,
		"ears": "wide", "tail": "stub", "antlers": true},
	"fox": {"fur": Color(0.9, 0.45, 0.12), "dark": Color(0.18, 0.11, 0.07), "light": Color(0.96, 0.94, 0.9),
		"body": Vector3(0.14, 0.14, 0.38), "leg": 0.36, "neck": 0.14, "head": Vector3(0.09, 0.09, 0.1), "snout": 0.13,
		"ears": "pointy", "tail": "fox"},
	"rabbit": {"fur": Color(0.93, 0.93, 0.95), "dark": Color(0.7, 0.66, 0.66), "light": Color(1, 1, 1),
		"body": Vector3(0.12, 0.13, 0.2), "leg": 0.16, "neck": 0.04, "head": Vector3(0.08, 0.08, 0.09), "snout": 0.04,
		"ears": "long", "tail": "puff", "hop": true},
}

var terrain: TerrainGen
var spec: Dictionary
var body: Node3D
var head: Node3D
var tail: Node3D
var wings: Array[Node3D] = []
var _legs: Array[Node3D] = []      ## [üst, alt] x 4: sol-ön, sağ-ön, sol-arka, sağ-arka
var _feet: Array[Vector3] = []
var _from: Array[Vector3] = []
var _to: Array[Vector3] = []
var _step := [-1.0, -1.0, -1.0, -1.0]
var _la := 0.3
var _lb := 0.3
var _height := 0.6
var _t := 0.0


func build(kind: String, p_terrain: TerrainGen, small := false) -> void:
	terrain = p_terrain
	if kind == "eagle":
		_build_bird()
		return
	spec = SPECS[kind]
	var fur := ModelKit.pbr("fur", spec["fur"])
	var dark := ModelKit.pbr("fur", spec["dark"])
	var light := ModelKit.pbr("fur", spec["light"])
	var eye := ModelKit.pbr("eye", Color(0.04, 0.03, 0.03))
	var b: Vector3 = spec["body"]
	var leg: float = spec["leg"]
	var thick: float = spec.get("thick", 1.0)
	_la = leg * 0.52
	_lb = leg * 0.5
	_height = leg + b.y * 0.55
	body = ModelKit.joint(self, Vector3(0, _height, 0), "Body")
	ModelKit.part(body, ModelKit.ellipsoid(b), fur)
	ModelKit.part(body, ModelKit.ellipsoid(Vector3(b.x * 0.95, b.y * 1.05, b.z * 0.5)), fur, Vector3(0, 0.02, b.z * 0.45))
	ModelKit.part(body, ModelKit.ellipsoid(Vector3(b.x * 0.7, b.y * 0.6, b.z * 0.5)), light, Vector3(0, -b.y * 0.35, b.z * 0.35), Vector3.ZERO, true)
	if spec.get("hump", false):
		ModelKit.part(body, ModelKit.ellipsoid(Vector3(b.x * 0.75, b.y * 0.55, b.z * 0.45)), dark, Vector3(0, b.y * 0.6, b.z * 0.3))

	# Boyun ve baş
	var nk: float = spec["neck"]
	var neck := ModelKit.joint(body, Vector3(0, b.y * 0.35, b.z * 0.78))
	neck.rotation.x = 0.5 if kind == "deer" else 1.1
	ModelKit.part(neck, ModelKit.limb(b.x * 0.55, b.x * 0.45, nk), fur, Vector3.ZERO, Vector3(PI, 0, 0))
	head = ModelKit.joint(neck, Vector3(0, nk + 0.02, 0))
	head.rotation.x = -neck.rotation.x
	var h: Vector3 = spec["head"]
	ModelKit.part(head, ModelKit.ellipsoid(h), fur)
	var sn: float = spec["snout"]
	ModelKit.part(head, ModelKit.limb(h.x * 0.55, h.x * 0.35, sn), light if kind == "fox" or kind == "wolf" else fur, Vector3(0, -h.y * 0.25, h.z * 0.6), Vector3(-PI * 0.5, 0, 0))
	ModelKit.part(head, ModelKit.ellipsoid(Vector3(h.x * 0.3, h.x * 0.25, h.x * 0.2)), eye, Vector3(0, -h.y * 0.2, h.z * 0.6 + sn + h.x * 0.3), Vector3.ZERO, true)
	for sx in [-1.0, 1.0]:
		ModelKit.part(head, ModelKit.ellipsoid(Vector3.ONE * h.x * 0.15), eye, Vector3(sx * h.x * 0.55, h.y * 0.25, h.z * 0.62), Vector3.ZERO, true)
		_ear(spec["ears"], sx, h, dark)
		if spec.get("tusks", false):
			ModelKit.part(head, ModelKit.limb(0.02, 0.008, 0.12), ModelKit.pbr("horn", Color(0.95, 0.92, 0.85)),
				Vector3(sx * h.x * 0.45, -h.y * 0.45, h.z * 0.6 + sn * 0.7), Vector3(-2.6, 0, sx * 0.3), true)
		if spec.get("antlers", false) and not small:
			var horn := ModelKit.pbr("horn", Color(0.45, 0.35, 0.22))
			var a := ModelKit.joint(head, Vector3(sx * h.x * 0.4, h.y * 0.8, 0))
			a.rotation = Vector3(-0.3, 0, -sx * 0.5)
			ModelKit.part(a, ModelKit.limb(0.022, 0.012, 0.42), horn, Vector3.ZERO, Vector3(PI, 0, 0))
			for k in 3:
				ModelKit.part(a, ModelKit.limb(0.014, 0.006, 0.16), horn, Vector3(0, 0.12 + k * 0.1, 0), Vector3(PI - 0.9, 0, sx * 0.2), true)

	# Kuyruk
	tail = ModelKit.joint(body, Vector3(0, b.y * 0.3, -b.z * 0.92))
	match spec["tail"]:
		"bushy", "fox":
			tail.rotation.x = 2.3
			var tl := 0.38 if kind == "wolf" else 0.42
			ModelKit.part(tail, ModelKit.ellipsoid(Vector3(0.07, tl * 0.55, 0.07)), fur, Vector3(0, -tl * 0.5, 0))
			if kind == "fox":
				ModelKit.part(tail, ModelKit.ellipsoid(Vector3(0.05, 0.08, 0.05)), light, Vector3(0, -tl * 0.95, 0), Vector3.ZERO, true)
		"thin":
			tail.rotation.x = 2.0
			ModelKit.part(tail, ModelKit.limb(0.025, 0.012, 0.28), fur)
		"puff":
			ModelKit.part(tail, ModelKit.ellipsoid(Vector3.ONE * 0.05), light)
		_:
			ModelKit.part(tail, ModelKit.ellipsoid(Vector3(0.05, 0.06, 0.04)), light if kind == "deer" else fur)

	# Bacaklar: ön ve arka; arka bacağın topuğu geride
	for i in 4:
		var front := i < 2
		var sx := -1.0 if i % 2 == 0 else 1.0
		var hip := ModelKit.joint(body, Vector3(sx * b.x * 0.55, -b.y * 0.25, (0.62 if front else -0.6) * b.z))
		var r := b.x * 0.32 * thick
		ModelKit.part(hip, ModelKit.limb(r, r * 0.7, _la), fur if front else fur)
		var knee := ModelKit.joint(hip, Vector3(0, -_la, 0))
		ModelKit.part(knee, ModelKit.limb(r * 0.7, r * 0.5, _lb - r * 0.5), dark)
		ModelKit.part(knee, ModelKit.ellipsoid(Vector3(r * 0.7, r * 0.45, r * 1.0)), dark, Vector3(0, -_lb + r * 0.2, r * 0.3), Vector3.ZERO, true)
		_legs.append(hip)
		_legs.append(knee)
		var f := hip.global_position if is_inside_tree() else hip.position + body.position
		f.y = 0.0
		_feet.append(f)
		_from.append(f)
		_to.append(f)


func _ear(kind: String, sx: float, h: Vector3, m: Material) -> void:
	match kind:
		"pointy":
			ModelKit.part(head, ModelKit.limb(h.x * 0.3, h.x * 0.05, h.y * 0.75), m, Vector3(sx * h.x * 0.55, h.y * 0.75, -h.z * 0.1), Vector3(PI, 0, sx * -0.25))
		"round":
			ModelKit.part(head, ModelKit.ellipsoid(Vector3(h.x * 0.25, h.x * 0.25, h.x * 0.1)), m, Vector3(sx * h.x * 0.7, h.y * 0.75, -h.z * 0.1))
		"wide":
			ModelKit.part(head, ModelKit.ellipsoid(Vector3(h.x * 0.55, h.x * 0.22, h.x * 0.1)), m, Vector3(sx * h.x * 1.1, h.y * 0.5, -h.z * 0.1), Vector3(0, 0, sx * 0.3))
		"floppy":
			ModelKit.part(head, ModelKit.ellipsoid(Vector3(h.x * 0.15, h.x * 0.5, h.x * 0.3)), m, Vector3(sx * h.x * 0.85, h.y * 0.1, -h.z * 0.1), Vector3(0, 0, sx * 0.3))
		"long":
			ModelKit.part(head, ModelKit.ellipsoid(Vector3(h.x * 0.22, h.y * 1.4, h.x * 0.12)), m, Vector3(sx * h.x * 0.35, h.y * 1.6, -h.z * 0.2), Vector3(-0.2, 0, sx * -0.15))


func _build_bird() -> void:
	var brown := ModelKit.pbr("feather", Color(0.35, 0.22, 0.12))
	var white := ModelKit.pbr("feather", Color(0.95, 0.95, 0.92))
	var beak := ModelKit.pbr("horn", Color(0.95, 0.75, 0.15))
	body = ModelKit.joint(self, Vector3.ZERO, "Body")
	ModelKit.part(body, ModelKit.ellipsoid(Vector3(0.18, 0.16, 0.45)), brown)
	head = ModelKit.joint(body, Vector3(0, 0.1, 0.45))
	ModelKit.part(head, ModelKit.ellipsoid(Vector3(0.12, 0.12, 0.14)), white)
	ModelKit.part(head, ModelKit.limb(0.04, 0.01, 0.12), beak, Vector3(0, -0.02, 0.12), Vector3(-PI * 0.55, 0, 0))
	for sx in [-1.0, 1.0]:
		ModelKit.part(head, ModelKit.ellipsoid(Vector3.ONE * 0.02), ModelKit.pbr("eye", Color(0.9, 0.7, 0.1)), Vector3(sx * 0.08, 0.03, 0.08), Vector3.ZERO, true)
		var w := ModelKit.joint(body, Vector3(sx * 0.15, 0.05, 0.05))
		ModelKit.part(w, ModelKit.ellipsoid(Vector3(0.65, 0.03, 0.24)), brown, Vector3(sx * 0.62, 0, 0))
		ModelKit.part(w, ModelKit.ellipsoid(Vector3(0.25, 0.025, 0.14)), brown, Vector3(sx * 1.15, 0, -0.05), Vector3.ZERO, true)
		wings.append(w)
	tail = ModelKit.joint(body, Vector3(0, 0, -0.4))
	ModelKit.part(tail, ModelKit.ellipsoid(Vector3(0.2, 0.02, 0.22)), white, Vector3(0, 0, -0.15))


## vel: dünya hızı, look: bakılacak nokta (yoksa null), moving_fast: koşu.
func update(delta: float, vel: Vector3, look: Variant, near_camera: bool) -> void:
	_t += delta
	if not wings.is_empty():
		var flap := sin(_t * (9.0 if vel.y > -1.0 else 3.0)) * (0.6 if vel.y > -1.0 else 0.15)
		wings[0].rotation.z = flap
		wings[1].rotation.z = -flap
		return
	var speed := Vector2(vel.x, vel.z).length()
	tail.rotation.y = sin(_t * (6.0 + speed)) * 0.35
	if look != null:
		IK.look(head, look, 0.8, clampf(delta * 5.0, 0.0, 1.0))
	if not near_camera:
		return
	_update_body()
	_update_feet(delta, vel, speed)


## Gövde yüksekliği ve eğimi ön/arka zemine göre.
func _update_body() -> void:
	var b: Vector3 = spec["body"]
	var s := global_transform.basis.get_scale().x
	var fwd := global_transform.basis.z.normalized()
	var p := global_position
	var fp := p + fwd * b.z * 0.6 * s
	var bp := p - fwd * b.z * 0.6 * s
	var fy := terrain.height(fp.x, fp.z)
	var by := terrain.height(bp.x, bp.z)
	var pitch := atan2(by - fy, b.z * 1.2 * s)
	body.rotation.x = lerp_angle(body.rotation.x, clampf(pitch, -0.5, 0.5), 0.2)
	body.position.y = _height + ((fy + by) * 0.5 - p.y) / s


func _update_feet(delta: float, vel: Vector3, speed: float) -> void:
	var s := global_transform.basis.get_scale().x
	var hop: bool = spec.get("hop", false)
	var stride := (0.18 + speed * 0.1) * s * (spec["leg"] as float) * 1.6
	var dur := clampf(0.34 - speed * 0.025, 0.11, 0.34)
	var lead := vel * dur * 0.6
	var fwd := global_transform.basis.z.normalized()
	for i in 4:
		var hip := _legs[i * 2]
		var home := hip.global_position + lead
		home.y = terrain.height(home.x, home.z)
		if _step[i] < 0.0:
			var free: bool = _step[_partner(i)] < 0.0 if hop else not _pair_stepping(i)
			if _feet[i].distance_to(home) > stride and free:
				_step[i] = 0.0
				_from[i] = _feet[i]
				_to[i] = home
			if _feet[i].distance_to(home) > stride * 4.0:
				_feet[i] = home  # Çok geride kaldı (ışınlanma)
		if _step[i] >= 0.0:
			_step[i] += delta / dur
			var t := minf(_step[i], 1.0)
			_feet[i] = _from[i].lerp(_to[i], t)
			_feet[i].y = lerpf(_from[i].y, _to[i].y, t) + sin(t * PI) * (0.12 + speed * 0.01) * s * (spec["leg"] as float)
			if t >= 1.0:
				_step[i] = -1.0
		var target := _feet[i] + Vector3(0, 0.03 * s, 0)
		var pole := _legs[i * 2 + 1].global_position + (fwd if i < 2 else -fwd) * s
		IK.two_bone(_legs[i * 2], _legs[i * 2 + 1], _la, _lb, target, pole)


## Zıplamada ön ayak arka ayakla sırayla basar.
func _partner(i: int) -> int:
	return [2, 3, 0, 1][i]


## Tırısta aynı anda yalnızca bir çapraz çift (sol-ön + sağ-arka) adım atar.
func _pair_stepping(i: int) -> bool:
	var other: Array = [[1, 2], [0, 3], [0, 3], [1, 2]][i]
	return _step[other[0]] >= 0.0 or _step[other[1]] >= 0.0
