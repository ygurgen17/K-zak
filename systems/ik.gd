class_name IK
extends RefCounted
## Ters kinematik: iki kemikli zincir (kalça-diz-ayak, omuz-dirsek-el)
## ve baş takibi. Uzuvlar eklemin yerel -Y yönünde uzanır.


## upper: kök eklem, lower: orta eklem (upper'ın çocuğu, -Y * la'da).
## target: uç noktanın dünyadaki hedefi, pole: bükülme yönü (dünya).
static func two_bone(upper: Node3D, lower: Node3D, la: float, lb: float, target: Vector3, pole: Vector3, weight := 1.0) -> void:
	var parent := upper.get_parent() as Node3D
	var inv := parent.global_transform.affine_inverse()
	var root := upper.position
	var to_t := inv * target - root
	var d := clampf(to_t.length(), absf(la - lb) + 0.01, la + lb - 0.001)
	var dir := to_t.normalized()
	var pd := inv * pole - root
	pd = pd - dir * pd.dot(dir)
	if pd.length_squared() < 1e-6:
		pd = Vector3.FORWARD - dir * Vector3.FORWARD.dot(dir)
	pd = pd.normalized()
	var a := acos(clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0))
	var up_dir := dir * cos(a) + pd * sin(a)
	var knee := root + up_dir * la
	var low_dir := (root + dir * d - knee).normalized()
	var ub := _aim_down(up_dir, pd)
	upper.basis = upper.basis.slerp(ub, weight) if weight < 1.0 else ub
	var lb_local := _aim_down(upper.basis.inverse() * low_dir, upper.basis.inverse() * pd)
	lower.basis = lower.basis.slerp(lb_local, weight) if weight < 1.0 else lb_local


## -Y ekseni 'down' yönüne, Z ekseni 'hint'e mümkün olduğunca bakan taban.
static func _aim_down(down: Vector3, hint: Vector3) -> Basis:
	var y := -down.normalized()
	var z := hint - y * hint.dot(y)
	if z.length_squared() < 1e-6:
		z = y.cross(Vector3.RIGHT)
	z = z.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, x.cross(y))


## Başı (yerel +Z ileri) hedefe çevirir; açı sınırlı ve yumuşak.
static func look(head: Node3D, target: Vector3, max_yaw: float, k: float) -> void:
	var parent := head.get_parent() as Node3D
	var local := parent.global_transform.affine_inverse() * target - head.position
	var yaw := clampf(atan2(local.x, local.z), -max_yaw, max_yaw)
	var pitch := clampf(-atan2(local.y, Vector2(local.x, local.z).length()), -0.5, 0.5)
	head.rotation.y = lerp_angle(head.rotation.y, yaw, k)
	head.rotation.x = lerp_angle(head.rotation.x, pitch, k)
