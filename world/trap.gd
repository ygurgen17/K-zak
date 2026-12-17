class_name Trap
extends Node3D
## Kapan: inmişken yere kurulur. Üstüne basan hayvan yakalanır; ayı ve
## Yeti sersemler. Bir kez çalışır.

var armed := true
var _jaw_l: MeshInstance3D
var _jaw_r: MeshInstance3D


func _ready() -> void:
	add_to_group("trap")
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.35, 0.35, 0.38)
	metal.metallic = 0.6
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.45
	bm.bottom_radius = 0.45
	bm.height = 0.05
	base.mesh = bm
	base.material_override = metal
	add_child(base)
	_jaw_l = _jaw(-1.0, metal)
	_jaw_r = _jaw(1.0, metal)


func _jaw(side: float, mat: Material) -> MeshInstance3D:
	var j := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.05, 0.05, 0.8)
	j.mesh = b
	j.material_override = mat
	j.position = Vector3(side * 0.4, 0.05, 0)
	add_child(j)
	return j


func spring() -> void:
	armed = false
	_jaw_l.position.x = -0.05
	_jaw_r.position.x = 0.05
	_jaw_l.position.y = 0.25
	_jaw_r.position.y = 0.25
	Sfx.play_at("chop", global_position, 4.0)
