class_name Arrow
extends Node3D
## Ok: düz uçar, ilk çarptığı hayvana ya da avcıya hasar verir.

const SPEED := 45.0
const LIFE := 1.1

var dir := Vector3.FORWARD
var damage := 2
var wildlife: Wildlife
var _life := LIFE


func _ready() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.4, 0.28, 0.15)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.02
	cm.height = 0.8
	mi.mesh = cm
	mi.material_override = m
	mi.rotation.x = PI * 0.5
	add_child(mi)
	look_at(global_position + dir, Vector3.UP)


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	var step := dir * SPEED * delta
	global_position += step
	if wildlife == null:
		return
	var a := wildlife.nearest_alive(global_position, 0.6)
	if a:
		a.take_hit(damage, global_position - dir)
		Sfx.play("chop", -2.0)
		queue_free()
		return
	var h := wildlife.nearest_hunter(global_position, 1.0)
	if h:
		h.take_hit(damage)
		Sfx.play("chop", -2.0)
		queue_free()
