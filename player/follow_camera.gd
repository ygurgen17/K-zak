class_name FollowCamera
extends Camera3D
## Oyuncuyu hareket yönünden takip eden kamera.
## Hız arttıkça uzaklaşır ve görüş açısı genişler; araziye gömülmez.
## Düşüşte kısa bir sarsıntı uygular.

var target: Player
var terrain: TerrainGen

var _dir := Vector3(0, 0, 1)
var _shake := 0.0


func _ready() -> void:
	fov = 68.0
	far = 700.0
	EventBus.player_crashed.connect(func(_s: String) -> void: _shake = 0.5)


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func snap() -> void:
	_dir = target.physics.forward_flat()
	global_position = _desired(0.0)
	look_at(target.physics.pos + _dir * 3.0 + Vector3.UP, Vector3.UP)


func _physics_process(delta: float) -> void:
	if target == null:
		return
	var p := target.physics
	var hv := Vector3(p.vel.x, 0.0, p.vel.z)
	# İnmişken kamera dönmez: yürüme çubuğu ekran yönüne göre çalışsın.
	if target.mounted:
		var want := hv.normalized() if hv.length() > 2.0 else p.forward_flat()
		_dir = _dir.lerp(want, 1.0 - exp(-3.0 * delta)).normalized()

	var spd := p.speed()
	global_position = global_position.lerp(_desired(spd), 1.0 - exp(-6.0 * delta))
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.3
	look_at(p.pos + _dir * 3.0 + Vector3.UP, Vector3.UP)
	fov = lerpf(fov, clampf(68.0 + spd * 0.6, 68.0, 92.0), 1.0 - exp(-3.0 * delta))


func _desired(spd: float) -> Vector3:
	var p := target.physics.pos
	var d := p - _dir * (6.5 + spd * 0.08) + Vector3.UP * (2.6 + spd * 0.03)
	d.y = maxf(d.y, terrain.height(d.x, d.z) + 1.2)
	return d
