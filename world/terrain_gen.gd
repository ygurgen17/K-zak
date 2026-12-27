class_name TerrainGen
extends RefCounted
## Dağın yükseklik fonksiyonu.
## Görsel mesh ve kayma fiziği aynı fonksiyonu kullanır; böylece
## görünen zemin ile fiziksel zemin her zaman birebir aynıdır.
## Oyuncu +Z yönünde (zirveden etekte doğru) iner.

## Zirveden bitiş çizgisine mesafe (m). Sonsuz modda çok uzun olur.
static var LENGTH := 2400.0
## Yolculuk modu: aşağı değil ileri giden, dönemeçli, yokuşlu koridor.
static var journey := false
## Koridor yarı genişliği (m) ve dağılım çarpanı (eşya/hayvan yan sapması).
static var road := 9.0
static var spread := 1.0
const RUNOUT := 220.0       ## Bitişten sonraki yavaşlama düzlüğü (m)
const HALF_WIDTH := 150.0   ## Pist merkezinden vadi duvarlarına (m)
const START_Z := -40.0      ## Üretimin başladığı nokta (başlangıcın arkası)

## Rampa (kicker) uzunluğu ve dudak sonrası düşüş mesafesi.
const KICKER_RAMP := 13.0
const KICKER_DROP := 1.5
const BIG_DIP_LEN := 38.0
const BIG_DIP_DEPTH := 3.5

var seed_value: int
## Her rampa: x, z (dudak), yükseklik, yarı genişlik
var kickers: Array[Vector4] = []
## Hızlı arama: 100 m'lik dilim -> o dilimi etkileyen rampalar
var _kick_buckets := {}
## Buz oranı artışı (Buzlu Geçit bölümü).
var ice_bias := 0.0
## Yol ayrımları: x = başlangıç z, y = bitiş z. Ortada sırt; +x (ekranda
## sol) riskli yol: sık ağaç, çok altın, ek rampa. -x güvenli yol.
var forks: Array[Vector2] = []
## Mağaralar: x, z, yön (-1 / +1: hangi vadi duvarında)
var caves: Array[Vector3] = []
const FORK_RIDGE := 13.0

var _noise_big := FastNoiseLite.new()
var _noise_small := FastNoiseLite.new()
var _noise_forest := FastNoiseLite.new()
var _noise_surface := FastNoiseLite.new()

## Zemin türleri
const SURF_SNOW := 0
const SURF_ICE := 1
const SURF_POWDER := 2


## Yolculuk: bölüme göre dönemeç/yokuş fazları.
var _jp := Vector3.ZERO


func _init(p_seed: int = 1337) -> void:
	seed_value = p_seed
	var pr := RandomNumberGenerator.new()
	pr.seed = p_seed * 13 + 5
	_jp = Vector3(pr.randf() * TAU, pr.randf() * TAU, pr.randf() * TAU)
	_noise_big.seed = p_seed
	_noise_big.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_big.frequency = 0.006
	_noise_big.fractal_octaves = 3
	_noise_small.seed = p_seed + 1
	_noise_small.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_small.frequency = 0.07
	_noise_small.fractal_type = FastNoiseLite.FRACTAL_NONE
	_noise_forest.seed = p_seed + 2
	_noise_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_forest.frequency = 0.012
	_noise_forest.fractal_octaves = 2
	_noise_surface.seed = p_seed + 3
	_noise_surface.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_surface.frequency = 0.009
	_noise_surface.fractal_octaves = 2
	_plan_forks_and_caves()
	_plan_lake()
	_place_kickers()


func _plan_forks_and_caves() -> void:
	if journey:
		_plan_camps()
		return
	var fz := [800.0, 1580.0]
	var cz := [480.0, 1720.0]
	if LENGTH > 5000.0:
		fz.clear()
		cz.clear()
		var z := 800.0
		while z < LENGTH - 400.0:
			fz.append(z)
			cz.append(z + 900.0)
			z += 1800.0
	for z: float in fz:
		forks.append(Vector2(z, z + 190.0))
	for i in cz.size():
		var z: float = cz[i]
		var side := 1.0 if i % 2 == 0 else -1.0
		caves.append(Vector3(center_x(z) + side * 106.0, z, side))


## Yol ayrımı penceresi (0..1) ve hangi ayrımda.
func fork_weight(z: float) -> float:
	for f in forks:
		if z > f.x - 30.0 and z < f.y + 30.0:
			return smoothstep(f.x - 30.0, f.x + 10.0, z) * (1.0 - smoothstep(f.y - 10.0, f.y + 30.0, z))
	return 0.0


func in_fork(z: float) -> bool:
	return fork_weight(z) > 0.05


func _place_kickers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 7
	var z := 170.0
	if journey:
		z = 260.0
	while z < LENGTH - 150.0:
		var x := center_x(z) + rng.randf_range(-45.0, 45.0)
		if journey:
			x = center_x(z) + rng.randf_range(-2.0, 2.0)
			var lip := rng.randf_range(1.6, 2.6)
			if not near_camp(z):
				kickers.append(Vector4(x, z, lip, minf(road - 2.0, 5.0)))
			z += rng.randf_range(260.0, 380.0)
			continue
		if in_fork(z) or in_fork(z + 40.0):
			x = center_x(z) + 24.0  # Ayrımda rampa riskli yolda
		# Her üçüncü rampa büyük: yüksek zıplama ödülleri için.
		var big := kickers.size() % 3 == 2
		kickers.append(Vector4(x, z, rng.randf_range(4.2, 5.0) if big else rng.randf_range(2.2, 3.4), 7.0 if big else 6.0))
		z += rng.randf_range(150.0, 230.0)
	for k in kickers:
		for b in range(int(floor((k.y - 70.0) / 100.0)), int(floor((k.y + 70.0) / 100.0)) + 1):
			if not _kick_buckets.has(b):
				_kick_buckets[b] = []
			_kick_buckets[b].append(k)


## Pist orta hattı; dağ düz bir yokuş değil, kıvrılarak iner.
func center_x(z: float) -> float:
	if journey:
		var ramp := smoothstep(0.0, 80.0, z)
		return ramp * (45.0 * sin(z * 0.009 + _jp.x) + 20.0 * sin(z * 0.02 + _jp.y)) + (1.0 - ramp) * (45.0 * sin(_jp.x) + 20.0 * sin(_jp.y))
	return 55.0 * sin(z * 0.0021) + 25.0 * sin(z * 0.0053 + 1.3)


## Ana iniş profili. Eğim yaklaşık %18 ile %42 arasında dalgalanır:
## dik yamaçlar ve daha yumuşak açık alanlar sırayla gelir.
func base_y(z: float) -> float:
	if journey:
		# Hafif genel iniş üstünde yokuşlar ve inişler; bitişte düz köy.
		var zj := clampf(z, 0.0, LENGTH)
		var hills := 10.0 * sin(zj * 0.007 + _jp.z) - 10.0 * sin(_jp.z) + 3.0 * sin(zj * 0.023 + 0.5)
		hills *= smoothstep(0.0, 120.0, zj) * (1.0 - smoothstep(LENGTH - 120.0, LENGTH, zj))
		return -0.035 * zj + hills - 0.01 * maxf(0.0, z - LENGTH)
	var zc := minf(z, LENGTH)
	var y := -0.30 * zc - 40.0 * (1.0 - cos(zc * 0.003))
	if z > LENGTH:
		y -= 0.04 * (z - LENGTH)
	return y


func height(x: float, z: float) -> float:
	var y := _journey_height(x, z) if journey else _slope_height(x, z)
	if lake.z > 0.0:
		var d := Vector2((x - lake.x) / lake.z, (z - lake.y) / lake.w).length()
		if d < 1.35:
			y = lerpf(y, lake_level - 0.35, smoothstep(1.35, 0.95, d))
	return y


func _slope_height(x: float, z: float) -> float:
	var lx := x - center_x(z)
	var y := base_y(z)
	var amp := smoothstep(START_Z, 70.0, z) * (1.0 - smoothstep(LENGTH, LENGTH + 80.0, z))
	y += _noise_big.get_noise_2d(x, z) * 8.0 * amp
	y += _noise_small.get_noise_2d(x, z) * 0.45 * amp
	# Vadi şekli: kenarlara doğru yükselir, en dışta dik duvarlar.
	y += lx * lx * 0.0009
	var fw := fork_weight(z)
	if fw > 0.0:
		# Ortadaki sırt yolu ikiye ayırır
		y += FORK_RIDGE * fw * (1.0 - smoothstep(2.0, 8.0, absf(lx)))
	var edge := HALF_WIDTH - 45.0
	var ax := absf(lx)
	if ax > edge:
		var d := ax - edge
		y += d * d * 0.028
	return y + _kicker_height(x, z)


func normal(x: float, z: float) -> Vector3:
	const E := 0.4
	var hl := height(x - E, z)
	var hr := height(x + E, z)
	var hd := height(x, z - E)
	var hu := height(x, z + E)
	return Vector3(hl - hr, 2.0 * E, hd - hu).normalized()


## Zemin türü: buz (kaygan), derin kar (yavaş) ya da normal kar.
func surface(x: float, z: float) -> int:
	if in_lake(x, z):
		return SURF_ICE
	if z < 60.0 or z > LENGTH - 20.0:
		return SURF_SNOW
	var v := _noise_surface.get_noise_2d(x, z)
	if v > 0.42 - ice_bias:
		return SURF_ICE
	if v < -0.45:
		return SURF_POWDER
	return SURF_SNOW


## 0..1 arası orman yoğunluğu.
func forest(x: float, z: float) -> float:
	return clampf(_noise_forest.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)


func _bucket(z: float) -> Array:
	return _kick_buckets.get(int(floor(z / 100.0)), [])


## Rampa ve iniş bölgesinde engel olmamalı.
func near_kicker(x: float, z: float) -> bool:
	for k: Vector4 in _bucket(z):
		if absf(x - k.x) < k.w + 6.0 and z > k.y - KICKER_RAMP - 25.0 and z < k.y + 45.0:
			return true
	return false


func _kicker_height(x: float, z: float) -> float:
	var total := 0.0
	for k: Vector4 in _bucket(z):
		var u := z - k.y
		var big := k.w >= 7.0
		if u < -KICKER_RAMP or u > (KICKER_DROP + BIG_DIP_LEN if big else KICKER_DROP):
			continue
		var dx := absf(x - k.x)
		if dx > k.w + 2.0:
			continue
		var wx := 1.0 - smoothstep(k.w, k.w + 2.0, dx)
		var h: float
		if u <= 0.0:
			var t := (u + KICKER_RAMP) / KICKER_RAMP
			h = k.z * t * t
		elif u <= KICKER_DROP:
			h = k.z * (1.0 - u / KICKER_DROP)
		else:
			# Büyük rampa: dudaktan sonra kar çukuru (yüksek uçuş, yumuşak iniş)
			h = -BIG_DIP_DEPTH * sin(PI * (u - KICKER_DROP) / BIG_DIP_LEN)
		total += h * wx
	return total


# ---------------------------------------------------------------- Yolculuk

## Konaklama kampları (kulübe + geniş düzlük).
var camps: Array[float] = []


func _plan_camps() -> void:
	camps.append(LENGTH * 0.5)


func near_camp(z: float) -> bool:
	for c in camps:
		if absf(z - c) < 70.0:
			return true
	return false


func _journey_height(x: float, z: float) -> float:
	var lx := x - center_x(z)
	var y := base_y(z)
	var amp := smoothstep(START_Z, 40.0, z)
	y += _noise_big.get_noise_2d(x, z) * 1.2 * amp
	y += _noise_small.get_noise_2d(x, z) * 0.25 * amp
	# Yol genişliği: kamplarda ve başlangıç/bitişte açılır.
	var w := road
	for c in camps:
		w = maxf(w, lerpf(road, 26.0, 1.0 - smoothstep(30.0, 60.0, absf(z - c))))
	w = maxf(w, lerpf(road, 30.0, 1.0 - smoothstep(10.0, 50.0, z)))
	w = maxf(w, lerpf(road, 40.0, smoothstep(LENGTH - 30.0, LENGTH + 20.0, z)))
	var ax := absf(lx)
	y += ax * ax * 0.002
	if ax > w:
		var d := ax - w
		# Dik koridor duvarı; yükseklik ~40 m'de doyar.
		y += 40.0 * (1.0 - exp(-(d * d * 0.32 + d * 0.6) / 40.0))
	return y + _kicker_height(x, z)


## Dönemeç keskinliği: önümüzdeki 60 m'de yön değişimi (rad, işaretli).
func turn_ahead(z: float) -> float:
	var a0 := atan(_center_slope(z))
	var a1 := atan(_center_slope(z + 60.0))
	return a1 - a0


func _center_slope(z: float) -> float:
	return (center_x(z + 1.0) - center_x(z - 1.0)) * 0.5



# ---------------------------------------------------------------- Donmuş göl

## Bitişin yanında göl çanağı: x, z, yarıçap x, yarıçap z (yoksa z = 0).
var lake := Vector4.ZERO
var lake_level := 0.0


func _plan_lake() -> void:
	var z := LENGTH + 90.0
	var x := center_x(z) + (55.0 if journey else 38.0)
	lake_level = height(x, z) - 0.6
	lake = Vector4(x, z, 21.0, 28.0)


func in_lake(x: float, z: float) -> bool:
	return lake.z > 0.0 and Vector2((x - lake.x) / lake.z, (z - lake.y) / lake.w).length() < 1.0
