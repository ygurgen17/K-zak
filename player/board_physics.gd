class_name BoardPhysics
extends RefCounted
## Snowboard kayma fiziği.
## Sahneden bağımsız saf mantıktır; testlerde tek başına çalıştırılabilir.
##
## Model:
## - Yerdeyken yerçekiminin eğim boyunca bileşeni hızlandırır.
## - Tahta kenarı (edge) yanal kaymayı söndürür; bu, dönüşü (carving) oluşturur.
## - Kar sürtünmesi + hava direnci (hızın karesi) ileri hızı azaltır.
## - Zemin oyuncunun altından hızla düşerse (rampa dudağı, tümsek) havalanır.
## - İnişte açı ve darbe hızı kontrol edilir: kötü iniş = düşme + hasar.

const GRAVITY := 9.81

var pos := Vector3.ZERO
var vel := Vector3.ZERO
## Tahtanın baktığı yön (yaw). 0 = +Z (yokuş aşağı).
var heading := 0.0
var grounded := true
var crashed_time := 0.0
var air_time := 0.0
var air_spin := 0.0
## Havadayken zeminden ulaşılan en yüksek mesafe ve kalkış hızı (ödül için).
var air_max_height := 0.0
var launch_speed := 0.0
## 0..1 titreme: soğukta dönüş zorlaşır.
var shiver := 0.0
## Havada takla girdisi (-1 geriye .. +1 öne) ve biriken takla açısı (rad).
var flip_input := 0.0
var air_flip := 0.0
var flip_rate := 4.5          ## Takla dönüş hızı (rad/s)
var flip_limit := 1.15        ## İnişte gövde bu açıdan fazla eğikse düşülür
## Havada tahtayı tutma (grab)
var grabbing := false
var grab_time := 0.0
var ground_normal := Vector3.UP
## Yanal kayma hızı (kar püskürtme efekti için).
var lateral_speed := 0.0
var braking := false
## Üzerinde kayılan zemin türü (TerrainGen.SURF_*).
var surface := 0
## Rüzgâr (fırtına): yatay itiş ivmesi (m/s²).
var wind := Vector3.ZERO
var _last_obstacles: Array[Vector4] = []
## Gaz (pedal / itme) basılı mı? Oyuncu her adımdan önce ayarlar.
var gas := false
var gassing := false
## 0..1 yorgunluk: enerji bitince sürtünme artar, gaz çalışmaz.
var fatigue := 0.0

# --- Ayarlar ---
var friction := 0.06          ## Kar sürtünme katsayısı
var drag := 0.0055            ## Hava direnci katsayısı
var edge_grip := 8.0          ## Yanal kaymayı söndürme hızı (1/s)
var carve_efficiency := 0.85  ## Dönüşte korunan hız oranı
var brake_decel := 7.0        ## Fren yavaşlaması (m/s²)
var jump_speed := 5.2         ## Zıplama hızı (m/s)
var launch_gap := 0.22        ## Havalanma eşiği (m)
var takeoff_speed := 1.2      ## Yüzeyden ayrılma hızı eşiği (m/s)
var air_spin_rate := 4.2      ## Havada dönüş hızı (rad/s)
var crash_impact := 20.0      ## Bu darbeden sert inişte düşülür
var air_assist := 2.6         ## Tuş bırakılınca gövdeyi iniş açısına getirir (rad/s)
var gas_accel := 4.0          ## Gaz ivmesi (m/s²)
var gas_top_speed := 24.0     ## Gazın etkili olduğu üst hız (m/s)
var crash_duration := 1.8     ## Düşüşten kalkma süresi (s)
var turn_mult := 1.0          ## Ekipmana göre dönüş çarpanı
var misalign_limit := 1.2     ## Bu açıdan (rad) fazla yan inişte düşülür


func reset(p_pos: Vector3, p_heading: float) -> void:
	pos = p_pos
	vel = Vector3.ZERO
	heading = p_heading
	grounded = true
	crashed_time = 0.0
	air_time = 0.0
	air_spin = 0.0


func forward_flat() -> Vector3:
	return Vector3(sin(heading), 0.0, cos(heading))


func speed() -> float:
	return vel.length()


func is_crashed() -> bool:
	return crashed_time > 0.0


## Bir fizik adımı. Oluşan olayları (hasar, düşme, iniş, numara) döndürür.
func step(dt: float, steer: float, brake: bool, jump: bool, terrain: TerrainGen, obstacles: Array[Vector4]) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	_last_obstacles = obstacles
	braking = brake and grounded and crashed_time <= 0.0
	gassing = gas and not brake and grounded and crashed_time <= 0.0 and fatigue < 1.0
	if crashed_time > 0.0:
		_step_crashed(dt, terrain)
	elif grounded:
		_step_ground(dt, steer, brake, jump, terrain, events)
	else:
		_step_air(dt, steer, terrain, events)
	_collide(obstacles, events)
	return events


func _step_ground(dt: float, steer: float, brake: bool, jump: bool, terrain: TerrainGen, events: Array[Dictionary]) -> void:
	var n := terrain.normal(pos.x, pos.z)
	# Zemin hızla aşağı kıvrılıyorsa (rampa dudağı, keskin tümsek) hız
	# vektörü yeni yüzeyden uzaklaşır: tahta zemini takip edemez, havalanır.
	if vel.dot(n) > takeoff_speed:
		_take_off()
		_step_air(dt, steer, terrain, events)
		return
	ground_normal = n
	var spd := vel.length()
	var turn := lerpf(2.2, 1.25, clampf(spd / 25.0, 0.0, 1.0)) * turn_mult * (1.0 - 0.35 * shiver)
	heading -= steer * turn * dt

	var fwd := _on_plane(forward_flat(), n)
	var side := n.cross(fwd).normalized()
	var g := Vector3(0.0, -GRAVITY, 0.0)
	vel += (g - n * g.dot(n)) * dt
	vel += (wind - n * wind.dot(n)) * dt

	var vf := vel.dot(fwd)
	var vs := vel.dot(side)
	surface = terrain.surface(pos.x, pos.z)
	var surf_grip := 1.0
	var surf_fric := 1.0
	match surface:
		TerrainGen.SURF_ICE:
			surf_grip = 0.3   # Buz: kenar tutmaz, kayarsın
			surf_fric = 0.35
		TerrainGen.SURF_POWDER:
			surf_grip = 1.2
			surf_fric = 3.0   # Derin kar: yavaşlatır
	var grip := edge_grip * (1.6 if brake else 1.0) * surf_grip
	var new_vs := vs * exp(-grip * dt)
	# Kenar, yanal hızı tahta eksenine yönlendirir (carving). Enerji asla
	# artmaz: yönlenen hızın %85'i korunur, kalanı karda kaybolur.
	var planar_sq := vf * vf + vs * vs
	var carved := sqrt(maxf(0.0, planar_sq - new_vs * new_vs))
	if vf != 0.0:
		vf = signf(vf) * lerpf(absf(vf), carved, carve_efficiency)
	lateral_speed = absf(new_vs)

	var decel := friction * surf_fric * (1.0 + fatigue) * GRAVITY * n.y + drag * vf * vf
	if brake:
		decel += brake_decel
	vf = move_toward(vf, 0.0, decel * dt)
	if gassing:
		var push := gas_accel * clampf(1.0 - absf(vf) / gas_top_speed, 0.0, 1.0)
		vf += push * dt if vf >= 0.0 else -push * dt
	vel = fwd * vf + side * new_vs

	if jump:
		vel += n * jump_speed
		if absf(vf) < 3.0:
			vel += fwd * 2.5  # Dururken zıplama = itme
		_take_off()
		pos += vel * dt
		return

	pos += vel * dt
	var h := terrain.height(pos.x, pos.z)
	if pos.y - h > launch_gap:
		_take_off()
	else:
		pos.y = h


func _step_air(dt: float, steer: float, terrain: TerrainGen, events: Array[Dictionary]) -> void:
	air_time += dt
	vel.y -= GRAVITY * dt
	vel += wind * dt
	vel -= vel * drag * vel.length() * dt
	var spin := -steer * air_spin_rate * dt
	# İniş yardımı: dönüş bırakılınca en yakın iniş yönüne (ileri/ters) hizalan
	if absf(steer) < 0.15:
		var hv := Vector2(vel.x, vel.z)
		if hv.length() > 3.0:
			var diff := wrapf(atan2(hv.x, hv.y) - heading, -PI, PI)
			if absf(diff) > PI * 0.5:
				diff = wrapf(diff + PI, -PI, PI)
			spin = clampf(diff, -air_assist * dt, air_assist * dt)
	heading += spin
	air_spin += spin
	if absf(flip_input) < 0.15:
		air_flip = move_toward(air_flip, round(air_flip / TAU) * TAU, air_assist * 1.2 * dt)
	else:
		air_flip += flip_input * flip_rate * dt
	if grabbing:
		grab_time += dt
	pos += vel * dt
	var h := terrain.height(pos.x, pos.z)
	air_max_height = maxf(air_max_height, pos.y - h)
	if pos.y <= h:
		_land(h, terrain, events)


func _land(h: float, terrain: TerrainGen, events: Array[Dictionary]) -> void:
	pos.y = h
	var n := terrain.normal(pos.x, pos.z)
	ground_normal = n
	var impact := maxf(0.0, -vel.dot(n))
	vel -= n * vel.dot(n)
	grounded = true

	var misalign := 0.0
	var hv := Vector3(vel.x, 0.0, vel.z)
	if hv.length() > 8.0:  # Yavaşken yan iniş sadece sendeletir
		var a := forward_flat().angle_to(hv.normalized())
		misalign = minf(a, PI - a)  # Ters (switch) iniş de geçerli

	# Takla yarım kaldıysa (baş aşağı / yan) iniş başarısız.
	var fr := fposmod(air_flip, TAU)
	var flip_dev := minf(fr, TAU - fr)
	if impact > crash_impact or misalign > misalign_limit or flip_dev > flip_limit:
		_crash(events, "landing", 8.0 + impact)
		return
	# Normal zıplama ve rampalar hasar vermez; yalnızca çok sert inişler.
	if impact > 12.0:
		events.append({"type": "damage", "amount": (impact - 12.0) * 3.0, "source": "landing"})

	var halves := int(round(absf(air_spin) / PI))
	var flips := int(round(absf(air_flip) / TAU))
	events.append({"type": "air", "height": air_max_height, "speed": launch_speed, "halves": halves, "flips": flips, "flip_dir": signf(air_flip), "time": air_time, "grab": grab_time >= 0.35})
	air_flip = 0.0
	if flips >= 1:
		events.append({"type": "trick", "name": ("Öne takla" if signf(events[-1]["flip_dir"]) > 0 else "Geriye takla") + (" x%d" % flips if flips > 1 else "")})
	elif halves >= 1:
		events.append({"type": "trick", "name": "%d°" % (halves * 180)})
	elif air_time > 1.0:
		events.append({"type": "trick", "name": "Uzun uçuş"})
	events.append({"type": "landed", "impact": impact})


func _step_crashed(dt: float, terrain: TerrainGen) -> void:
	crashed_time -= dt
	vel.x = move_toward(vel.x, 0.0, 8.0 * dt)
	vel.z = move_toward(vel.z, 0.0, 8.0 * dt)
	var h := terrain.height(pos.x + vel.x * dt, pos.z + vel.z * dt)
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	if pos.y > h + 0.05:
		vel.y -= GRAVITY * dt
		pos.y = maxf(h, pos.y + vel.y * dt)
	else:
		vel.y = 0.0
		pos.y = h
	if crashed_time <= 0.0:
		_recover(terrain)


func _recover(terrain: TerrainGen) -> void:
	crashed_time = 0.0
	grounded = true
	var n := terrain.normal(pos.x, pos.z)
	var downhill := Vector2(n.x, n.z)
	heading = atan2(downhill.x, downhill.y) if downhill.length() > 0.01 else 0.0
	# Önünde engel varsa yana dönerek kalk (ağaca kilitlenmesin).
	var fwd := Vector2(sin(heading), cos(heading))
	var p2 := Vector2(pos.x, pos.z)
	for o in _last_obstacles:
		var to := Vector2(o.x, o.y) - p2
		var d := to.length()
		if d < o.z + 4.0 and d > 0.001 and fwd.dot(to / d) > 0.5:
			var side := signf(fwd.x * to.y - fwd.y * to.x)
			heading += (0.9 if side >= 0.0 else -0.9)
			break


func _crash(events: Array[Dictionary], source: String, damage: float) -> void:
	crashed_time = crash_duration
	air_flip = 0.0
	vel *= 0.35
	grounded = true
	events.append({"type": "crash", "source": source})
	events.append({"type": "damage", "amount": damage, "source": source})


## Dışarıdan düşürme (hayvana / Yeti'ye çarpma).
func force_crash() -> void:
	crashed_time = crash_duration
	air_flip = 0.0
	vel *= 0.3


func _take_off() -> void:
	grounded = false
	air_time = 0.0
	air_spin = 0.0
	air_max_height = 0.0
	air_flip = 0.0
	grab_time = 0.0
	launch_speed = vel.length()


## Engeller: x, z, yarıçap, tepe yüksekliği. Üstünden atlanabilir.
func _collide(obstacles: Array[Vector4], events: Array[Dictionary]) -> void:
	var p2 := Vector2(pos.x, pos.z)
	for o in obstacles:
		if pos.y > o.w:
			continue
		var d := p2 - Vector2(o.x, o.y)
		var min_d := o.z + 0.35
		var dl := d.length()
		if dl >= min_d or dl < 0.0001:
			continue
		var nrm := d / dl
		pos.x = o.x + nrm.x * min_d
		pos.z = o.y + nrm.y * min_d
		p2 = Vector2(pos.x, pos.z)
		var v2 := Vector2(vel.x, vel.z)
		var into := -v2.dot(nrm)
		if into <= 0.0:
			continue
		v2 += nrm * into * 1.25
		vel.x = v2.x
		vel.z = v2.y
		if crashed_time > 0.0:
			continue
		if into > 10.0:
			_crash(events, "obstacle", 5.0 + into * 1.0)
		elif into > 4.0:
			events.append({"type": "damage", "amount": (into - 4.0) * 1.5, "source": "obstacle"})


static func _on_plane(v: Vector3, n: Vector3) -> Vector3:
	var p := v - n * v.dot(n)
	return p.normalized() if p.length_squared() > 0.000001 else Vector3.FORWARD


## Şu an inilse iniş başarılı olur mu (HUD göstergesi için).
func landing_ok() -> bool:
	if grounded:
		return true
	var fr := fposmod(air_flip, TAU)
	if minf(fr, TAU - fr) > flip_limit * 0.85:
		return false
	var hv := Vector3(vel.x, 0.0, vel.z)
	if hv.length() <= 8.0:
		return true
	var a := forward_flat().angle_to(hv.normalized())
	return minf(a, PI - a) <= misalign_limit * 0.85
