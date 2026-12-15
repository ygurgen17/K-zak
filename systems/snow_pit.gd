class_name SnowPit
extends Node3D
## Kürekle kazılmış kar çukuru: rüzgârdan korur (orta düzey dinlenme)
## ve ateş yakmak için gereklidir.

const RANGE := 2.6
const HEAL_PER_SEC := 0.8
const ENERGY_PER_SEC := 3.0

var has_fire := false


static func nearest_in_range(tree: SceneTree, at: Vector3) -> SnowPit:
	for n in tree.get_nodes_in_group("snow_pit"):
		var p := n as SnowPit
		if p and Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() <= RANGE:
			return p
	return null


func _ready() -> void:
	add_to_group("snow_pit")
	var hole := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 1.25
	hm.bottom_radius = 1.0
	hm.height = 0.06
	hm.radial_segments = 16
	hole.mesh = hm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.55, 0.64, 0.8)
	dark.roughness = 1.0
	hole.material_override = dark
	hole.position.y = 0.02
	add_child(hole)
	var mound := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.2
	tm.outer_radius = 1.75
	tm.rings = 16
	tm.ring_segments = 6
	mound.mesh = tm
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.93, 0.95, 1.0)
	snow.roughness = 0.9
	mound.material_override = snow
	mound.scale = Vector3(1, 0.7, 1)
	mound.position.y = 0.1
	add_child(mound)
