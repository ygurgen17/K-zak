class_name Cabin
extends Node3D
## Dağ kulübesi: kontrol noktası, mini market ve güvenli dinlenme yeri.
## Yakınındayken hayvanlar yaklaşmaz; içeride hızla ısınır ve dinlenirsin.

const RANGE := 9.0
const SAFE_RANGE := 16.0
const HEAL_PER_SEC := 4.0
const ENERGY_PER_SEC := 8.0
const WARM_PER_SEC := 6.0

var index := 0


static func nearest_in_range(tree: SceneTree, at: Vector3, r := RANGE) -> Cabin:
	for n in tree.get_nodes_in_group("cabin"):
		var c := n as Cabin
		if c and Vector2(c.global_position.x - at.x, c.global_position.z - at.z).length() <= r:
			return c
	return null


## Oyuncunun yeniden doğacağı nokta (kapının önü).
func spawn_point() -> Vector3:
	return global_position + global_transform.basis.z * 4.5


func _ready() -> void:
	add_to_group("cabin")
	var logs := _mat(Color(0.42, 0.27, 0.15))
	var dark := _mat(Color(0.25, 0.16, 0.1))
	var snow := _mat(Color(0.93, 0.95, 1.0))
	var stone := _mat(Color(0.45, 0.45, 0.48))

	_box(Vector3(5.0, 4.0, 6.0), Vector3(0, -1.8, 0), stone)
	_box(Vector3(4.6, 2.8, 5.6), Vector3(0, 1.5, 0), logs)
	for side in [-1.0, 1.0]:
		var roof := _box(Vector3(3.3, 0.25, 6.4), Vector3(side * 1.25, 3.6, 0), dark)
		roof.rotation.z = -side * 0.62
		var cap := _box(Vector3(3.3, 0.12, 6.4), Vector3(side * 1.27, 3.76, 0), snow)
		cap.rotation.z = -side * 0.62
	_box(Vector3(0.5, 1.6, 0.5), Vector3(1.2, 4.3, -1.5), stone)
	_box(Vector3(1.1, 1.9, 0.1), Vector3(0, 1.05, 2.82), dark)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.75, 0.35)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.65, 0.25)
	glow.emission_energy_multiplier = 2.0
	for x in [-1.5, 1.5]:
		_box(Vector3(0.8, 0.7, 0.1), Vector3(x, 1.8, 2.82), glow)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.omni_range = 10.0
	light.light_energy = 1.6
	light.position = Vector3(0, 1.8, 3.6)
	add_child(light)
	var sign := Label3D.new()
	sign.text = "KULÜBE %d" % (index + 1)
	sign.font_size = 72
	sign.outline_size = 14
	sign.position = Vector3(0, 5.2, 0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(sign)


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	add_child(mi)
	return mi


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m
