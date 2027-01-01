class_name Humanoid
extends Node3D
## İnsan benzeri iskelet ve model: oyuncu, kaçak avcı ve Yeti bunu
## kullanır. Yüzü yerel +Z'ye bakar. Bacak ve kollar IK ile hedefe
## uzanır; yürürken ayaklar araziye basar.

const LEG_A := 0.44
const LEG_B := 0.44
const ARM_A := 0.28
const ARM_B := 0.27
const HIP_Y := 0.95

var hips: Node3D
var spine: Node3D
var head: Node3D
var legs: Array[Node3D] = []   ## [üst0, alt0, üst1, alt1]
var arms: Array[Node3D] = []
var hands: Array[Node3D] = []
## Renk değiştirilebilir malzemeler (kozmetik): jacket, hat
var mats := {}

var _phase := 0.0


## opts: jacket, pants, hat, skin, boots, gloves (renk), fur (bool: tüm gövde kürk),
## goggles (bool), pack (bool), unique (bool: malzemeler kopyalanır).
func build(opts: Dictionary) -> void:
	var fur: bool = opts.get("fur", false)
	var uniq: bool = opts.get("unique", false)
	var cloth := func(kind: String, key: String, c: Color) -> BaseMaterial3D:
		var m := ModelKit.pbr("fur" if fur else kind, opts.get(key, c))
		if uniq:
			m = m.duplicate()
			mats[key] = m
		return m
	var jacket: BaseMaterial3D = cloth.call("fabric", "jacket", Color(0.95, 0.42, 0.08))
	var pants: BaseMaterial3D = cloth.call("fabric", "pants", Color(0.12, 0.15, 0.28))
	var skin := ModelKit.pbr("fur" if fur else "skin", opts.get("skin", Color(0.86, 0.68, 0.55)))
	var boots := ModelKit.pbr("fur" if fur else "rubber", opts.get("boots", Color(0.15, 0.13, 0.12)))
	var gloves := ModelKit.pbr("fur" if fur else "rubber", opts.get("gloves", Color(0.1, 0.1, 0.12)))

	hips = ModelKit.joint(self, Vector3(0, HIP_Y, 0), "Hips")
	ModelKit.part(hips, ModelKit.ellipsoid(Vector3(0.17, 0.12, 0.12)), pants, Vector3(0, 0.02, 0))
	spine = ModelKit.joint(hips, Vector3(0, 0.08, 0), "Spine")
	# Gövde: bele doğru daralan torna profili
	var torso := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.15, 0.02), Vector2(0.17, 0.2), Vector2(0.2, 0.38),
		Vector2(0.17, 0.48), Vector2(0.07, 0.53), Vector2(0.0, 0.54)])
	var t := ModelKit.part(spine, ModelKit.lathe(torso, 14), jacket)
	t.scale = Vector3(1.0, 1.0, 0.72)
	if opts.get("pack", false):
		ModelKit.part(spine, ModelKit.ellipsoid(Vector3(0.15, 0.2, 0.08)), ModelKit.pbr("fabric", Color(0.2, 0.3, 0.2)), Vector3(0, 0.3, -0.15), Vector3.ZERO, true)
	# Atkı
	ModelKit.part(spine, ModelKit.lathe(PackedVector2Array([Vector2(0.075, -0.04), Vector2(0.1, 0.0), Vector2(0.09, 0.05), Vector2(0.07, 0.06)]), 12),
		ModelKit.pbr("fur" if fur else "fabric", Color(0.75, 0.1, 0.12) if not fur else opts.get("skin", Color.WHITE)), Vector3(0, 0.53, 0))

	head = ModelKit.joint(spine, Vector3(0, 0.58, 0), "Head")
	ModelKit.part(head, ModelKit.ellipsoid(Vector3(0.1, 0.12, 0.11)), skin, Vector3(0, 0.1, 0.01))
	ModelKit.part(head, ModelKit.ellipsoid(Vector3(0.025, 0.035, 0.03)), skin, Vector3(0, 0.08, 0.115), Vector3.ZERO, true)  # burun
	if not fur:
		var hat: BaseMaterial3D = cloth.call("plastic", "hat", Color(0.95, 0.95, 0.97))
		ModelKit.part(head, ModelKit.lathe(PackedVector2Array([Vector2(0.125, 0.0), Vector2(0.125, 0.05), Vector2(0.1, 0.12), Vector2(0.05, 0.155), Vector2(0.0, 0.16)]), 16),
			hat, Vector3(0, 0.12, -0.005))
	if opts.get("goggles", false):
		ModelKit.part(head, ModelKit.ellipsoid(Vector3(0.105, 0.035, 0.03)), ModelKit.pbr("eye", Color(1.0, 0.55, 0.15)), Vector3(0, 0.145, 0.095), Vector3(-0.2, 0, 0), true)
	else:
		for sx in [-0.04, 0.04]:
			ModelKit.part(head, ModelKit.ellipsoid(Vector3(0.014, 0.014, 0.01)), ModelKit.pbr("eye", Color(0.05, 0.05, 0.06)), Vector3(sx, 0.13, 0.1), Vector3.ZERO, true)

	for side in [-1.0, 1.0]:
		# Bacak: uyluk, baldır, bot
		var thigh := ModelKit.joint(hips, Vector3(side * 0.1, 0, 0))
		ModelKit.part(thigh, ModelKit.limb(0.085, 0.065, LEG_A - 0.05), pants)
		var shin := ModelKit.joint(thigh, Vector3(0, -LEG_A, 0))
		ModelKit.part(shin, ModelKit.limb(0.065, 0.05, LEG_B - 0.06), pants)
		ModelKit.part(shin, ModelKit.ellipsoid(Vector3(0.065, 0.06, 0.13)), boots, Vector3(0, -LEG_B + 0.02, 0.05))
		legs.append(thigh)
		legs.append(shin)
		# Kol: üst kol, ön kol, eldiven
		var sh := ModelKit.joint(spine, Vector3(side * 0.21, 0.44, 0))
		ModelKit.part(sh, ModelKit.ellipsoid(Vector3(0.07, 0.07, 0.07)), jacket)
		ModelKit.part(sh, ModelKit.limb(0.06, 0.05, ARM_A - 0.04), jacket)
		var fore := ModelKit.joint(sh, Vector3(0, -ARM_A, 0))
		ModelKit.part(fore, ModelKit.limb(0.05, 0.042, ARM_B - 0.05), jacket)
		var hand := ModelKit.joint(fore, Vector3(0, -ARM_B, 0))
		ModelKit.part(hand, ModelKit.ellipsoid(Vector3(0.045, 0.06, 0.035)), gloves, Vector3(0, -0.03, 0))
		arms.append(sh)
		arms.append(fore)
		hands.append(hand)
	rest()


## Kollar yanda, bacaklar düz.
func rest() -> void:
	for n in legs + arms:
		n.basis = Basis()
	for i in 2:
		arms[i * 2].rotation.z = (-1.0 if i == 0 else 1.0) * -0.15


## side: 0 sol (-x), 1 sağ (+x). Hedefler dünya koordinatında.
func leg_to(side: int, target: Vector3, pole: Vector3) -> void:
	IK.two_bone(legs[side * 2], legs[side * 2 + 1], LEG_A, LEG_B, target, pole)


func arm_to(side: int, target: Vector3, pole: Vector3) -> void:
	IK.two_bone(arms[side * 2], arms[side * 2 + 1], ARM_A, ARM_B, target, pole)


## Omzun dünya konumu.
func shoulder(side: int) -> Vector3:
	return arms[side * 2].global_position


## Yürüyüş: ayaklar sırayla adım atar ve araziye basar; kollar zıt sallanır.
## ground: Callable(x, z) -> y (dünya). speed m/sn.
func walk(delta: float, speed: float, ground: Callable) -> void:
	var b := global_transform.basis.orthonormalized()
	var fwd := b.z
	var s := maxf(global_transform.basis.get_scale().x, 0.01)
	_phase += delta * (2.0 + speed * 2.2) / s
	var stride := clampf(speed * 0.18, 0.0, 0.45) * s
	var lift := clampf(speed * 0.08, 0.0, 0.14) * s
	var low := 1e9
	var feet: Array[Vector3] = []
	for side in 2:
		var ph := _phase + (PI if side == 1 else 0.0)
		var p := hips.global_position + b.x * ((side * 2 - 1) * 0.1 * s) + fwd * (sin(ph) * stride * 0.5)
		var gy: float = ground.call(p.x, p.z)
		p.y = gy + 0.05 * s + maxf(cos(ph), 0.0) * lift
		low = minf(low, gy)
		feet.append(p)
	# Kalça yüksekliği: eğimde alçalır ki iki ayak da yere yetişsin
	var want := low + (HIP_Y - 0.02) * s
	var hp := global_position.y + HIP_Y * s
	hips.position.y = HIP_Y + clampf(want - hp, -0.35 * s, 0.0) / s
	for side in 2:
		leg_to(side, feet[side], feet[side] + fwd + b.y * 0.5)
	for side in 2:
		var ph := _phase + (0.0 if side == 1 else PI)
		var sp := shoulder(side)
		arm_to(side, sp - b.y * 0.5 * s + fwd * sin(ph) * stride * 0.6 + b.x * ((side * 2 - 1) * 0.08 * s), sp - fwd * 0.5)
