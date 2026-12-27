class_name DayNight
extends Node
## Gün-gece döngüsü: saat ilerler; güneş, gökyüzü, ortam ışığı ve sis
## saate göre değişir. Gece daha soğuk ve karanlıktır.

## Gerçek saniye başına oyun saati.
const HOURS_PER_SEC := 1.0 / 20.0

var hour := 10.0
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
## Fırtına sisi gibi ek sis (Weather ayarlar).
var extra_fog := 0.0
## Olay sisi (fırtınadan bağımsız)
var event_fog := 0.0

# Saat anahtar kareleri: saat, gök üstü, ufuk, güneş rengi, güneş enerjisi, ortam, sis rengi, sis yoğunluğu, güneş açısı
const KEYS := [
	[0.0, Color(0.02, 0.03, 0.08), Color(0.12, 0.15, 0.26), Color(0.5, 0.6, 1.0), 0.35, 0.28, Color(0.12, 0.15, 0.25), 0.008, -40.0],
	[5.5, Color(0.04, 0.05, 0.12), Color(0.2, 0.22, 0.35), Color(0.55, 0.62, 1.0), 0.3, 0.3, Color(0.18, 0.2, 0.3), 0.007, -15.0],
	[7.0, Color(0.25, 0.35, 0.6), Color(0.98, 0.7, 0.5), Color(1.0, 0.7, 0.45), 0.9, 0.45, Color(0.75, 0.65, 0.65), 0.005, -8.0],
	[10.0, Color(0.32, 0.52, 0.82), Color(0.78, 0.86, 0.95), Color(1.0, 0.96, 0.9), 1.3, 0.55, Color(0.8, 0.86, 0.94), 0.0035, -35.0],
	[15.0, Color(0.32, 0.52, 0.82), Color(0.8, 0.86, 0.94), Color(1.0, 0.95, 0.88), 1.25, 0.55, Color(0.8, 0.86, 0.94), 0.0035, -30.0],
	[18.0, Color(0.16, 0.18, 0.38), Color(0.95, 0.58, 0.38), Color(1.0, 0.62, 0.38), 1.0, 0.4, Color(0.62, 0.5, 0.55), 0.006, -10.0],
	[19.5, Color(0.06, 0.07, 0.18), Color(0.35, 0.28, 0.4), Color(0.7, 0.6, 0.9), 0.45, 0.32, Color(0.25, 0.24, 0.35), 0.007, -25.0],
	[24.0, Color(0.02, 0.03, 0.08), Color(0.12, 0.15, 0.26), Color(0.5, 0.6, 1.0), 0.35, 0.28, Color(0.12, 0.15, 0.25), 0.008, -40.0],
]


func setup(start_hour: float, p_sun: DirectionalLight3D, p_env: Environment, p_sky: ShaderMaterial) -> void:
	hour = start_hour
	sun = p_sun
	env = p_env
	sky_mat = p_sky
	apply()


func _process(delta: float) -> void:
	advance(delta * HOURS_PER_SEC)


func advance(hours: float) -> void:
	hour = fposmod(hour + hours, 24.0)
	apply()


## 0 (gündüz) .. 1 (gece)
func night_factor() -> float:
	if hour >= 7.5 and hour <= 17.5:
		return 0.0
	if hour > 17.5 and hour < 20.0:
		return (hour - 17.5) / 2.5
	if hour >= 5.0 and hour < 7.5:
		return 1.0 - (hour - 5.0) / 2.5
	return 1.0


func clock_text() -> String:
	return "%02d:%02d" % [int(hour), int(fposmod(hour, 1.0) * 60.0)]


func apply() -> void:
	if sun == null:
		return
	var a: Array = KEYS[0]
	var b: Array = KEYS[1]
	for i in KEYS.size() - 1:
		if hour >= KEYS[i][0] and hour <= KEYS[i + 1][0]:
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var t := (hour - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0]))
	var top := (a[1] as Color).lerp(b[1], t)
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", (a[2] as Color).lerp(b[2], t))
	sky_mat.set_shader_parameter("ground_color", top.lerp(Color(0.6, 0.65, 0.75), 0.4))
	sky_mat.set_shader_parameter("night", night_factor())
	sky_mat.set_shader_parameter("cloud_cover", 1.0 + extra_fog * 20.0)
	sun.light_color = (a[3] as Color).lerp(b[3], t)
	sun.light_energy = lerpf(a[4], b[4], t)
	env.ambient_light_energy = lerpf(a[5], b[5], t)
	env.fog_light_color = (a[6] as Color).lerp(b[6], t)
	env.fog_density = lerpf(a[7], b[7], t) + extra_fog + event_fog
	sun.rotation_degrees = Vector3(lerpf(a[8], b[8], t), 120.0 + hour * 4.0, 0.0)
