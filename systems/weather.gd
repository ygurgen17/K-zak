class_name Weather
extends Node3D
## Kar fırtınası: önce uyarı, sonra yoğun kar, sis, yandan rüzgâr ve
## hızlanan soğuk. Bölüm ayarına göre rastgele gelir.

const WARN_TIME := 5.0

var player: Player
var day_night: DayNight
var camera: Camera3D
## Fırtınalar arası ortalama süre (sn). 0 = fırtına yok.
var interval := 0.0
var storming := false
## 0..1 fırtına şiddeti (geçişler yumuşak).
var intensity := 0.0

var _timer := 0.0
var _left := 0.0
var _warned := false
var _wind_dir := Vector3.RIGHT
var _snow: CPUParticles3D
var _rng := RandomNumberGenerator.new()


func setup(p_player: Player, p_day: DayNight, p_cam: Camera3D, p_interval: float, seed_value: int) -> void:
	player = p_player
	day_night = p_day
	camera = p_cam
	interval = p_interval
	_rng.seed = seed_value
	_timer = _rng.randf_range(interval * 0.4, interval) if interval > 0.0 else INF
	_build_snow()


## Testler ve olaylar için: fırtınayı hemen başlat.
func start_storm(duration := 30.0) -> void:
	storming = true
	_left = duration
	_wind_dir = Vector3(1.0 if _rng.randf() < 0.5 else -1.0, 0, 0)
	EventBus.message.emit("KAR FIRTINASI!")
	EventBus.hint.emit("storm", "Fırtınada görüş düşer, rüzgâr iter ve hızlı üşürsün. Kulübe ya da ateş bul")


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if not storming:
		_timer -= delta
		if _timer <= WARN_TIME and not _warned:
			_warned = true
			EventBus.message.emit("Fırtına yaklaşıyor…")
		if _timer <= 0.0:
			_warned = false
			start_storm(_rng.randf_range(25.0, 40.0))
	else:
		_left -= delta
		if _left <= 0.0:
			storming = false
			_timer = _rng.randf_range(interval * 0.7, interval * 1.3)
			EventBus.message.emit("Fırtına dindi")
	intensity = move_toward(intensity, 1.0 if storming else 0.0, delta / 4.0)
	# Rüzgâr: yön zaman içinde salınır
	var gust := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.0013)
	player.physics.wind = _wind_dir * 3.2 * intensity * gust
	player.storm = intensity
	if day_night:
		day_night.extra_fog = 0.03 * intensity
	_snow.emitting = intensity > 0.05
	if camera:
		_snow.global_position = camera.global_position + (-camera.global_transform.basis.z) * 12.0
		_snow.gravity = Vector3(_wind_dir.x * 14.0 * intensity, -9.0, 0)


func _build_snow() -> void:
	_snow = CPUParticles3D.new()
	_snow.amount = 220 if Profile.graphics == 0 else 500
	_snow.lifetime = 2.0
	_snow.local_coords = false
	_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents = Vector3(22, 10, 22)
	_snow.direction = Vector3(0, -1, 0)
	_snow.spread = 10.0
	_snow.initial_velocity_min = 2.0
	_snow.initial_velocity_max = 4.0
	_snow.emitting = false
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1, 1, 1, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	_snow.mesh = q
	add_child(_snow)
