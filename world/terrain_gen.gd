class_name TerrainGen
extends RefCounted
## Dağın yükseklik fonksiyonu.
## Görsel mesh ve kayma fiziği aynı fonksiyonu kullanır; böylece
## görünen zemin ile fiziksel zemin her zaman birebir aynıdır.
## Oyuncu +Z yönünde (zirveden etekte doğru) iner.

## Zirveden bitiş çizgisine mesafe (m). Sonsuz modda çok uzun olur.
static var LENGTH := 2400.0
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

var _noise_big := FastNoiseLite.new()
var _noise_small := FastNoiseLite.new()
var _noise_forest := FastNoiseLite.new()
var _noise_surface := FastNoiseLite.new()

## Zemin türleri
const SURF_SNOW := 0
const SURF_ICE := 1
const SURF_POWDER := 2


func _init(p_seed: int = 1337) -> void:
	seed_value = p_seed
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
	_place_kickers()


func _place_kickers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 7
	var z := 170.0
	while z < LENGTH - 150.0:
		var x := center_x(z) + rng.randf_range(-45.0, 45.0)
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
	return 55.0 * sin(z * 0.0021) + 25.0 * sin(z * 0.0053 + 1.3)


## Ana iniş profili. Eğim yaklaşık %18 ile %42 arasında dalgalanır:
## dik yamaçlar ve daha yumuşak açık alanlar sırayla gelir.
func base_y(z: float) -> float:
	var zc := minf(z, LENGTH)
	var y := -0.30 * zc - 40.0 * (1.0 - cos(zc * 0.003))
	if z > LENGTH:
		y -= 0.04 * (z - LENGTH)
	return y


func height(x: float, z: float) -> float:
	var lx := x - center_x(z)
	var y := base_y(z)
	var amp := smoothstep(START_Z, 70.0, z) * (1.0 - smoothstep(LENGTH, LENGTH + 80.0, z))
	y += _noise_big.get_noise_2d(x, z) * 8.0 * amp
	y += _noise_small.get_noise_2d(x, z) * 0.45 * amp
	# Vadi şekli: kenarlara doğru yükselir, en dışta dik duvarlar.
	y += lx * lx * 0.0009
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
