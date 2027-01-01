class_name Player
extends Node3D
## Oyuncu: girişleri okur, BoardPhysics'i çalıştırır; can, enerji, sıcaklık
## ve çantayı yönetir. Tahtadan inip yürümeyi, kazmayı, odun kesmeyi,
## ateş yakmayı, silahla vurmayı ve zıplama ödüllerini sağlar.

signal mounted_changed(mounted: bool)

const SUBSTEPS := 2
const DISMOUNT_MAX_SPEED := 2.0
const MOUNT_RANGE := 2.8
const TREE_RANGE := 5.0
const DIG_TIME := 4.0
const CHOP_TIME := 2.5
const DIG_ENERGY := 4.0
const CHOP_ENERGY := 3.0
const WALK_SPEED := 3.2
const ATTACK_COOLDOWN := 0.55
const ATTACK_ENERGY := 2.0

# Enerji tüketimi
const ENERGY_PER_METER := 1.0 / 28.0
const ENERGY_GAS_PER_SEC := 1.6
const ENERGY_JUMP := 1.5
const ENERGY_REST_PER_SEC := 1.0
const EXHAUSTION_DAMAGE_PER_SEC := 0.6

# Sıcaklık (birim/sn)
const COLD_BASE := 0.25
const COLD_PER_SPEED := 0.015
const COLD_RESTING := 0.25
const PIT_WARM := 0.8
const FIRE_WARM := 4.0
const FREEZE_DAMAGE_PER_SEC := 1.2

var physics := BoardPhysics.new()
var health: HealthComponent
var energy: EnergyComponent
var temperature: TemperatureComponent
var needs: NeedsComponent
var inventory: Inventory
var terrain: TerrainGen
var world: World
var wildlife: Wildlife
## Bölümün soğuk çarpanı (gece / orman daha soğuk).
var level_cold := 1.0
## Süreye karşı yolculukta false: açlık/susuzluk/soğuk işlemez.
var survival := true
## Enerji harcama çarpanı (yolculukta gaz sık kullanıldığı için düşük).
var energy_mult := 1.0
## Gün-gece (gece daha soğuk) ve fırtına şiddeti (0..1).
var day_night: DayNight
var storm := 0.0
## false olduğunda oyuncu girdisi alınmaz (bitiş / ölüm).
var controls_enabled := true
## Bitişten sonra otomatik yavaşlama.
var auto_brake := false
## Tahtanın üstünde mi (false = indi, yürüyebilir).
var mounted := true
## Kulübenin içinde mi?
var inside := false
## Süren iş: "" / "dig" / "chop"
var action := ""
var action_left := 0.0
var action_total := 0.0
## Güç geliştirmesine bağlı iş hızı çarpanı.
var work_speed := 1.0
## Düşmeden art arda ödüllü zıplama sayısı.
var streak := 0

var _rider: Node3D
var _ride_root: Node3D
var _board: MeshInstance3D
var _sled: Node3D
var _skis: Node3D
var _body: Humanoid
var _tool: Node3D
var _shovel_mesh: Node3D
var _axe_mesh: Node3D
var _weapon_mesh: Node3D
var _spray: CPUParticles3D
var _breath: CPUParticles3D
var _wind: AudioStreamPlayer
var _slide: AudioStreamPlayer
var _parked := Transform3D.IDENTITY
var _up := Vector3.UP
var _lean := 0.0
var _pitch := 0.0
var _crouch := 0.0
var _fall_tilt := 0.0
var _steer := 0.0
var _last_pos := Vector3.ZERO
var _work_sound_t := 0.0
var _attack_cd := 0.0
var _attack_anim := 0.0
var _lamp: SpotLight3D
var _jacket_mat: BaseMaterial3D
var _hat_mat: BaseMaterial3D


func setup(p_terrain: TerrainGen, p_world: World) -> void:
	terrain = p_terrain
	world = p_world
	var sx := terrain.center_x(0.0)
	place_at(Vector3(sx, 0.0, 0.0))


## Oyuncuyu bir noktaya koyar (başlangıç / kontrol noktası).
func place_at(at: Vector3) -> void:
	at.y = terrain.height(at.x, at.z)
	physics.reset(at, 0.0)
	physics.heading = _downhill_heading()
	global_position = physics.pos
	_last_pos = physics.pos


func _ready() -> void:
	health = HealthComponent.new()
	health.name = "Health"
	add_child(health)
	energy = EnergyComponent.new()
	energy.name = "Energy"
	add_child(energy)
	temperature = TemperatureComponent.new()
	temperature.name = "Temperature"
	add_child(temperature)
	needs = NeedsComponent.new()
	needs.name = "Needs"
	add_child(needs)
	inventory = Inventory.new()
	inventory.name = "Inventory"
	add_child(inventory)
	# Çanta profille aynı sözlüğü paylaşır: her değişiklik kaydedilir.
	inventory.counts = Profile.inventory
	inventory.changed.connect(Profile.mark_changed)
	_build_visual()
	apply_loadout()
	energy.current = energy.max_energy
	Profile.changed.connect(apply_loadout)
	EventBus.level_up.connect(func(_l: int) -> void:
		apply_loadout()
		health.current = health.max_health
		health.changed.emit(health.current, health.max_health)
		energy.current = energy.max_energy
		energy.changed.emit(energy.current, energy.max_energy))
	_wind = Sfx.make_loop("wind", self)
	_wind.volume_db = -18.0
	_wind.play()
	_slide = Sfx.make_loop("slide", self)
	_slide.volume_db = -40.0
	_slide.play()


## Kuşanılan model ve geliştirmeleri fiziğe ve görsele uygular.
func apply_loadout() -> void:
	var old_max := health.max_health
	health.max_health = 100.0 + Profile.bonus_health()
	if health.current >= old_max - 0.01:
		health.current = health.max_health
	health.current = minf(health.current, health.max_health)
	health.changed.emit(health.current, health.max_health)
	health.shield = has_buff("shield")
	energy.max_energy = 100.0 + 25.0 * Profile.upgrade_level("energy") + Profile.bonus_energy()
	energy.current = minf(energy.current, energy.max_energy)
	energy.changed.emit(energy.current, energy.max_energy)
	var p := Profile.upgrade_level("power")
	physics.gas_accel = 4.0 * (1.0 + 0.25 * p) * (0.6 if needs.injury == "leg" else 1.0)
	work_speed = 1.0 + 0.2 * p
	var m := Profile.ride_model()
	# Yıpranma: %30 altında tutuş ve hız düşer
	var wear := clampf(Profile.ride_durability() / 30.0, 0.0, 1.0)
	var worn_grip := lerpf(0.6, 1.0, wear)
	var worn_fric := lerpf(1.4, 1.0, wear)
	if Profile.riding_ski():
		physics.friction = 0.055 * m["friction"] * worn_fric
		physics.drag = 0.005 * m["drag"]
		physics.edge_grip = 10.0 * m["grip"] * worn_grip
		physics.turn_mult = 1.25 * m["turn"]
		physics.misalign_limit = 1.0  # Kayaklar çaprazlanır
		physics.jump_speed = 4.8
		physics.brake_decel = 8.5
	elif Profile.riding_sled():
		physics.friction = 0.075 * m["friction"] * worn_fric
		physics.drag = 0.0068 * m["drag"]
		physics.edge_grip = 6.5 * m["grip"] * worn_grip
		physics.turn_mult = 0.8 * m["turn"]
		physics.misalign_limit = 99.0  # Kızak yan inişte devrilmez
		physics.jump_speed = 4.2
		physics.brake_decel = 9.0
	else:
		physics.friction = 0.06 * m["friction"] * worn_fric
		physics.drag = 0.0055 * m["drag"]
		physics.edge_grip = 8.0 * m["grip"] * worn_grip
		physics.turn_mult = 1.0 * m["turn"]
		physics.misalign_limit = 1.2
		physics.jump_speed = 5.2
		physics.brake_decel = 7.0
	# Seviye ve güçlendirmeler
	physics.jump_speed *= Profile.jump_mult() * (1.2 if has_buff("jump") else 1.0)
	physics.crash_impact = 20.0 + 0.4 * (Profile.level - 1)
	physics.gas_top_speed = 24.0 * (1.0 + 0.03 * Profile.skill("speed"))
	physics.gas_accel *= 1.0 + 0.04 * Profile.skill("speed")
	var acro := Profile.skill("acrobat")
	physics.air_spin_rate = 4.2 * (1.0 + 0.06 * acro)
	physics.flip_rate = 4.5 * (1.0 + 0.06 * acro)
	physics.flip_limit = 1.15 + 0.04 * acro
	physics.misalign_limit += 0.04 * acro
	if has_buff("speed"):
		physics.gas_accel *= 1.1
		physics.gas_top_speed *= 1.1
		physics.friction *= 0.9
	if has_buff("power"):
		physics.gas_accel *= 1.1
	if _board:
		var sled := Profile.riding_sled()
		var ski := Profile.riding_ski()
		_board.visible = not sled and not ski
		_sled.visible = sled
		_skis.visible = ski
		(_board.material_override as BaseMaterial3D).albedo_color = Profile.cosmetic_color("board")
		_jacket_mat.albedo_color = Profile.cosmetic_color("jacket")
		_hat_mat.albedo_color = Profile.cosmetic_color("hat")


# ---------------------------------------------------------------- Eylemler

func can_dismount() -> bool:
	return mounted and controls_enabled and physics.grounded and not physics.is_crashed() \
		and physics.speed() < DISMOUNT_MAX_SPEED and not health.is_dead


## İnmişken tahtaya / kızağa yeterince yakın mı?
func can_mount() -> bool:
	return not mounted and action == "" and _parked.origin.distance_to(physics.pos) <= MOUNT_RANGE


func toggle_mount() -> void:
	if mounted:
		if not can_dismount():
			EventBus.message.emit("Önce dur (fren)")
			return
		mounted = false
		physics.vel = Vector3.ZERO
		_parked = _ride_root.global_transform
		EventBus.message.emit("Mola verdin")
		EventBus.hint.emit("camp", "Yürüyebilirsin. KAZ ile çukur aç, sonra ATEŞ YAK")
	else:
		if not can_mount():
			EventBus.message.emit("Tahtana geri yürü")
			return
		mounted = true
		action = ""
		physics.pos = _parked.origin
		physics.pos.y = terrain.height(physics.pos.x, physics.pos.z)
		physics.vel = Vector3.ZERO
		physics.heading = _downhill_heading()
		_ride_root.transform = Transform3D.IDENTITY
		_last_pos = physics.pos
	mounted_changed.emit(mounted)


## Silahla vur: menzildeki en yakın hayvana hasar verir.
func attack() -> void:
	if _attack_cd > 0.0 or health.is_dead or not controls_enabled or action != "":
		return
	if energy.current < ATTACK_ENERGY:
		EventBus.message.emit("Vurmak için enerjin yok")
		return
	var w := Profile.weapon_model()
	_attack_cd = ATTACK_COOLDOWN
	_attack_anim = 0.3
	energy.drain(ATTACK_ENERGY)
	Sfx.play("jump", -6.0, 0.15)
	if w.get("ranged", false):
		var ar := Arrow.new()
		# Eğim boyunca nişan: ok yamaçla paralel uçar
		var n := terrain.normal(physics.pos.x, physics.pos.z)
		ar.dir = (BoardPhysics._on_plane(physics.forward_flat(), n) + Vector3(0, 0.04, 0)).normalized()
		ar.damage = attack_damage(int(w["damage"]))
		ar.wildlife = wildlife
		get_parent().add_child(ar)
		ar.global_position = physics.pos + Vector3(0, 1.3, 0) + ar.dir * 0.8
		_attack_cd = 0.9
		Sfx.play("bow", -3.0)
		return
	var yeti := get_tree().get_first_node_in_group("yeti") as Yeti
	if yeti and yeti.global_position.distance_to(physics.pos) < float(w["reach"]) + 2.5:
		if not yeti.take_hit():
			EventBus.message.emit("Yeti'ye silah işlemez: KAÇ!" if not yeti.boss else "Önce kapanla sersemlet!")
		return
	if wildlife == null:
		return
	var hunter := wildlife.nearest_hunter(physics.pos, float(w["reach"]) + 0.5)
	if hunter:
		hunter.take_hit(attack_damage(int(w["damage"])))
		Sfx.play("chop", -2.0)
		return
	var target := wildlife.nearest_alive(physics.pos, w["reach"])
	if target:
		target.take_hit(maxi(1, attack_damage(int(w["damage"])) - (1 if needs.injury == "arm" else 0)), physics.pos)
		Sfx.play("chop", -2.0)


## Çarpışma sonucu düşme (hayvan, Yeti).
func knock_down(msg: String, damage: float) -> void:
	if not mounted or physics.is_crashed():
		return
	physics.force_crash()
	streak = 0
	if damage > 0.0:
		health.damage(damage * float(Profile.helmet_model()["crash"]) * Profile.fall_resist(), "collision")
	EventBus.player_crashed.emit("animal")
	EventBus.message.emit(msg)


## Kürekle kar kaz: çukur dinlenmeyi artırır ve ateş için gereklidir.
func start_dig() -> void:
	if mounted:
		EventBus.message.emit("Kazmak için önce dur ve in")
	elif action != "":
		return
	elif SnowPit.nearest_in_range(get_tree(), physics.pos) != null:
		EventBus.message.emit("Burada zaten çukur var")
	else:
		_begin("dig", DIG_TIME / (1.0 + 0.4 * Profile.upgrade_level("shovel")) / work_speed)


## Baltayla yakındaki ağaçtan odun kes.
func start_chop() -> void:
	if mounted:
		EventBus.message.emit("Odun kesmek için önce dur ve in")
	elif action != "":
		return
	elif not Profile.owned.get("axe", false):
		EventBus.message.emit("Balta yok: marketten al")
	elif world.nearest_tree_distance(physics.pos) > TREE_RANGE:
		EventBus.message.emit("Bir ağaca yaklaş")
	else:
		_begin("chop", CHOP_TIME / work_speed)


func _begin(kind: String, duration: float) -> void:
	action = kind
	action_total = duration
	action_left = duration
	_work_sound_t = 0.0
	physics.vel = Vector3.ZERO


func action_ratio() -> float:
	return 1.0 - action_left / action_total if action != "" else 0.0


func _finish_action() -> void:
	var kind := action
	action = ""
	if kind == "dig":
		energy.drain(DIG_ENERGY)
		var pit := SnowPit.new()
		get_parent().add_child(pit)
		pit.global_position = Vector3(physics.pos.x, terrain.height(physics.pos.x, physics.pos.z), physics.pos.z)
		EventBus.message.emit("Çukur hazır: daha iyi dinlenirsin, ateş yakabilirsin")
	elif kind == "melt":
		var n := mini(3 - inventory.count(ItemDB.WATER), 3)
		inventory.add(ItemDB.WATER, n)
		EventBus.message.emit("Kar eridi: +%d Su" % n)
	elif kind == "tea":
		inventory.take(ItemDB.WATER)
		inventory.add(ItemDB.TEA)
		EventBus.message.emit("Sıcak çay hazır")
	elif kind == "chop":
		energy.drain(CHOP_ENERGY)
		var amount := 1 + Profile.upgrade_level("axe")
		inventory.add(ItemDB.WOOD, amount)
		EventBus.message.emit("+%d Odun" % amount)


func near_cabin() -> Cabin:
	return Cabin.nearest_in_range(get_tree(), physics.pos)


## Dinlenme düzeyi: kulübe / ateş (hızlı) > çukur (orta) > açıkta (az).
func rest_state() -> String:
	if mounted:
		return ""
	if inside:
		return "inside"
	if near_cabin() != null:
		return "cabin"
	if Cave.nearest_in_range(get_tree(), physics.pos) != null:
		return "cave"
	if Campfire.nearest_in_range(get_tree(), physics.pos) != null:
		return "fire"
	if SnowPit.nearest_in_range(get_tree(), physics.pos) != null:
		return "pit"
	return "open"


## Envanterdeki bir eşyayı kullanır. Sonucu mesaj olarak bildirir.
func use_item(id: String) -> void:
	if health.is_dead:
		return
	if id == ItemDB.LIGHTER or id == ItemDB.WOOD:
		try_light_fire()
		return
	if id == ItemDB.TRAP:
		place_trap()
		return
	if not inventory.has(id):
		EventBus.message.emit("%s yok" % ItemDB.display_name(id))
		return
	if id == ItemDB.MEAT and (mounted or not near_heat()):
		EventBus.message.emit("Eti pişirmek için ateş ya da kulübe gerekli")
		return
	var data: Dictionary = ItemDB.ITEMS[id]
	match id:
		ItemDB.MEDKIT:
			if health.current >= health.max_health and needs.injury == "":
				EventBus.message.emit("Canın zaten dolu")
				return
			needs.heal_injury()
		ItemDB.BANDAGE:
			if needs.injury == "":
				EventBus.message.emit("Yaran yok")
				return
			needs.heal_injury()
		ItemDB.REPAIR:
			if Profile.ride_durability() >= 100.0:
				EventBus.message.emit("Tahtan zaten sağlam")
				return
			Profile.durability[Profile.equipped["ride"]] = 100.0
			Profile.mark_changed()
		_:
			var useful: bool = (data["energy"] > 0.0 and energy.current < energy.max_energy) \
				or (data["health"] > 0.0 and health.current < health.max_health) \
				or (data["hunger"] > 0.0 and needs.hunger < 95.0) \
				or (data["thirst"] > 0.0 and needs.thirst < 95.0) \
				or (data["warm"] > 0.0 and temperature.current < 95.0)
			if not useful:
				EventBus.message.emit("Şimdi gerek yok")
				return
	inventory.take(id)
	Sfx.play("eat" if data["hunger"] > 0.0 or data["thirst"] > 0.0 else "pickup", -3.0)
	energy.restore(data["energy"])
	health.heal(data["health"])
	needs.eat(data["hunger"])
	needs.drink(data["thirst"])
	temperature.change(data["warm"])
	var parts: Array[String] = []
	for k: String in ["health", "energy", "hunger", "thirst", "warm"]:
		if data[k] > 0.0:
			parts.append("+%d %s" % [int(data[k]), {"health": "can", "energy": "enerji", "hunger": "tokluk", "thirst": "su", "warm": "sıcaklık"}[k]])
	if id == ItemDB.BANDAGE or id == ItemDB.MEDKIT:
		parts.append("yara sarıldı")
	if id == ItemDB.REPAIR:
		parts.append("tahta tamir edildi")
	EventBus.message.emit("%s: %s" % [ItemDB.display_name(id), ", ".join(parts)])


## Kapan kur (inmişken, önüne).
func place_trap() -> void:
	if mounted:
		EventBus.message.emit("Kapan kurmak için dur ve in")
		return
	if not inventory.take(ItemDB.TRAP):
		EventBus.message.emit("Kapan yok: marketten al")
		return
	var t := Trap.new()
	get_parent().add_child(t)
	var at := physics.pos + physics.forward_flat() * 1.4
	at.y = terrain.height(at.x, at.z) + 0.03
	t.global_position = at
	EventBus.message.emit("Kapan kuruldu")
	Sfx.play("chop", -4.0)


## Ateş başında ya da kulübede mi (pişirme, kar eritme)?
func near_heat() -> bool:
	return inside or near_cabin() != null or Campfire.nearest_in_range(get_tree(), physics.pos) != null


## Matarayla kar erit: su (en fazla 3).
func melt_snow() -> void:
	if not Profile.owned.get("canteen", false):
		EventBus.message.emit("Matara yok: marketten al")
	elif mounted or not near_heat():
		EventBus.message.emit("Kar eritmek için ateş ya da kulübe gerekli")
	elif inventory.count(ItemDB.WATER) >= 3:
		EventBus.message.emit("Matara dolu")
	elif not Profile.can_carry(ItemDB.WATER):
		EventBus.message.emit("Çanta dolu")
	elif action == "":
		_begin("melt", 3.0)


## Termosla çay demle: 1 su -> 1 sıcak çay.
func brew_tea() -> void:
	if not Profile.owned.get("thermos", false):
		EventBus.message.emit("Termos yok: marketten al")
	elif mounted or not near_heat():
		EventBus.message.emit("Çay için ateş ya da kulübe gerekli")
	elif not inventory.has(ItemDB.WATER):
		EventBus.message.emit("Önce kar eritip su yap")
	elif action == "":
		_begin("tea", 2.5)


func try_light_fire() -> void:
	if mounted:
		EventBus.message.emit("Ateş için önce dur ve tahtadan in")
		return
	var pit := SnowPit.nearest_in_range(get_tree(), physics.pos)
	if pit == null:
		EventBus.message.emit("Önce kar kaz: çukursuz ateş yanmaz")
		return
	if Campfire.nearest_in_range(get_tree(), physics.pos) != null:
		EventBus.message.emit("Ateş zaten yanıyor")
		return
	if not inventory.has(ItemDB.LIGHTER):
		EventBus.message.emit("Çakmağın yok")
		return
	if not inventory.has(ItemDB.WOOD):
		EventBus.message.emit("Odun yok: baltayla kes ya da marketten al")
		return
	inventory.take(ItemDB.LIGHTER)
	inventory.take(ItemDB.WOOD)
	var fire := Campfire.new()
	get_parent().add_child(fire)
	fire.global_position = pit.global_position
	pit.has_fire = true
	EventBus.fire_lit.emit(fire.global_position)
	EventBus.message.emit("Ateş yandı: hızlı dinlenme")


# ---------------------------------------------------------------- Döngü

func _physics_process(delta: float) -> void:
	_attack_cd -= delta
	_attack_anim -= delta
	_update_sound(delta)
	if survival:
		_update_temperature(delta)
		_update_needs(delta)
	_tick_buffs(delta)
	_breath.emitting = temperature.current < 70.0 or Animal.night > 0.4
	_t_since_trick += delta
	if _t_since_trick > 5.0 and physics.grounded:
		chain = 0
	if inside:
		# Şömine başında: hızlı ısınma, dinlenme, iyileşme
		temperature.change(10.0 * delta)
		energy.restore(Cabin.ENERGY_PER_SEC * 1.25 * delta)
		health.heal(Cabin.HEAL_PER_SEC * 1.25 * delta)
		physics.vel = Vector3.ZERO
		_tick_action(delta)
		return
	var active := controls_enabled and not health.is_dead
	# Havada VUR = tahtayı tut (grab); yerde = silahla vur
	physics.grabbing = active and mounted and not physics.grounded and Input.is_action_pressed("attack")
	if active and Input.is_action_just_pressed("attack") and (physics.grounded or not mounted):
		attack()
	if not mounted:
		_on_foot(delta, active)
		_update_visual(delta, 0.0)
		return

	var steer_in := 0.0
	var brake := auto_brake
	var jump := false
	var gas := false
	if active:
		steer_in = Input.get_axis("steer_left", "steer_right")
		if Profile.tilt:
			steer_in += tilt_steer()
		# Hassasiyet eğrisi: yerde küçük hareketler yumuşak; havada doğrudan.
		if physics.grounded:
			steer_in = signf(steer_in) * pow(absf(steer_in), 1.5)
		else:
			steer_in = clampf(steer_in * 1.2, -1.0, 1.0)
		brake = brake or Input.is_action_pressed("brake")
		jump = Input.is_action_just_pressed("jump")
		gas = Input.is_action_pressed("accelerate")
		if jump and physics.grounded and not physics.is_crashed():
			Sfx.play("jump", -6.0)
	_steer = move_toward(_steer, steer_in, delta * (5.0 if physics.grounded else 14.0))

	physics.gas = gas
	var flip := 0.0
	if active:
		flip = TouchControls.stick_y + Input.get_axis("flip_back", "flip_forward")
	physics.flip_input = clampf(flip, -1.0, 1.0)
	physics.fatigue = 1.0 if energy.is_empty() else 0.0
	var drowsy := clampf((25.0 - needs.sleep) / 25.0, 0.0, 1.0) * 0.6
	physics.shiver = clampf(maxf(temperature.shiver(), drowsy) + (0.2 if needs.injury == "arm" else 0.0), 0.0, 1.0)
	var obstacles := world.obstacles_near(physics.pos.z)
	var dt := delta / SUBSTEPS
	var was_grounded := physics.grounded
	for i in SUBSTEPS:
		var events := physics.step(dt, _steer, brake, jump and i == 0, terrain, obstacles)
		for e in events:
			_handle_event(e)
	_spend_energy(delta, jump and was_grounded)
	match physics.surface:
		TerrainGen.SURF_ICE:
			EventBus.hint.emit("ice", "Mavi zemin buz: kenar tutmaz, kayarsın. Erken dön")
		TerrainGen.SURF_POWDER:
			EventBus.hint.emit("powder", "Derin kar: yavaşlatır. GAZ ver ya da çevresinden dolaş")
	_update_visual(delta, _steer)


## İnmişken: yürü, işi sürdür, dinlen.
func _on_foot(delta: float, active: bool) -> void:
	if _tick_action(delta):
		_last_pos = physics.pos
		return

	var move := Vector2.ZERO
	if active:
		move = TouchControls.walk_vec
		move.x += Input.get_axis("steer_left", "steer_right")
		move.y += Input.get_axis("brake", "accelerate")
		move = move.limit_length(1.0)
	if move.length() > 0.1:
		var cam := get_viewport().get_camera_3d()
		var fwd := Vector3(0, 0, 1)
		if cam:
			fwd = -cam.global_transform.basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var dir := (fwd * move.y + right * move.x).normalized() * move.length()
		var v := dir * WALK_SPEED * (0.6 if needs.injury == "leg" else 1.0)
		physics.pos += v * delta
		_push_out_of_obstacles()
		physics.pos.y = terrain.height(physics.pos.x, physics.pos.z)
		physics.vel = v
		physics.heading = atan2(dir.x, dir.z)
	else:
		physics.vel = Vector3.ZERO
	_last_pos = physics.pos
	_rest(delta)


## Süren işi ilerletir. İş varsa true.
func _tick_action(delta: float) -> bool:
	if action == "":
		return false
	physics.vel = Vector3.ZERO
	action_left -= delta
	_work_sound_t -= delta
	if _work_sound_t <= 0.0:
		_work_sound_t = 0.6
		Sfx.play({"dig": "dig", "chop": "chop"}.get(action, "click"), -4.0)
	if action_left <= 0.0:
		_finish_action()
	return true


func _push_out_of_obstacles() -> void:
	for o in world.obstacles_near(physics.pos.z):
		var d := Vector2(physics.pos.x - o.x, physics.pos.z - o.y)
		var min_d := o.z + 0.35
		if d.length() < min_d and d.length() > 0.0001:
			var n := d.normalized() * min_d
			physics.pos.x = o.x + n.x
			physics.pos.z = o.y + n.y


func _rest(delta: float) -> void:
	if needs.thirst < 20.0:
		delta *= 0.5  # Susuzken dinlenme yarı verimli
	match rest_state():
		"cabin":
			health.heal(Cabin.HEAL_PER_SEC * delta)
			energy.restore(Cabin.ENERGY_PER_SEC * delta)
		"fire":
			health.heal(Campfire.HEAL_PER_SEC * delta)
			energy.restore(Campfire.ENERGY_PER_SEC * delta)
		"cave":
			health.heal(Cave.HEAL_PER_SEC * delta)
			energy.restore(Cave.ENERGY_PER_SEC * delta)
			var cv := Cave.nearest_in_range(get_tree(), physics.pos)
			if cv and not cv.looted:
				cv.loot(self)
		"pit":
			health.heal(SnowPit.HEAL_PER_SEC * delta)
			energy.restore(SnowPit.ENERGY_PER_SEC * delta)
		_:
			energy.restore(ENERGY_REST_PER_SEC * delta)


## Vücut sıcaklığı: ısınma kaynakları ya da soğuk (hız = rüzgâr).
func _update_needs(delta: float) -> void:
	if health.is_dead or not controls_enabled:
		return
	var mult := 0.6
	if mounted:
		mult = 1.0 + (0.5 if physics.gassing else 0.0)
	if inside:
		mult = 0.4
	var night := day_night.night_factor() if day_night else 0.0
	needs.tick(delta, mult, night)
	if needs.hunger <= 0.0:
		health.damage(0.5 * delta, "hunger")
	if needs.thirst <= 0.0:
		health.damage(0.8 * delta, "thirst")
	if needs.hunger < 30.0:
		EventBus.hint.emit("hunger", "Acıktın: Besin ya da pişmiş et ye")
	if needs.thirst < 30.0:
		EventBus.hint.emit("thirst", "Susadın: matarayla ateşte kar erit, su iç")
	if needs.sleep < 30.0:
		EventBus.hint.emit("sleepy", "Uykun geldi: dönüşlerin ağırlaşır. Kulübede uyu")


func _update_temperature(delta: float) -> void:
	if health.is_dead or not controls_enabled:
		return
	var night := day_night.night_factor() if day_night else 0.0
	var cold := level_cold * (1.0 - 0.08 * Profile.skill("endurance")) * float(Profile.jacket_model()["cold"]) * float(Profile.gloves_model()["cold"]) * (1.0 + 0.5 * night) * (1.0 + 1.5 * storm)
	if Cabin.nearest_in_range(get_tree(), physics.pos) != null and not mounted:
		temperature.change(Cabin.WARM_PER_SEC * delta)
	elif Campfire.nearest_in_range(get_tree(), physics.pos) != null:
		temperature.change(FIRE_WARM * delta)
	elif not mounted and Cave.nearest_in_range(get_tree(), physics.pos) != null:
		temperature.change(Cave.WARM_PER_SEC * delta)
	elif not mounted and SnowPit.nearest_in_range(get_tree(), physics.pos) != null:
		temperature.change(PIT_WARM * delta)
	elif has_buff("warm"):
		pass
	elif mounted:
		temperature.change(-(COLD_BASE + physics.speed() * COLD_PER_SPEED) * cold * delta)
	else:
		temperature.change(-COLD_RESTING * cold * delta)
	if temperature.is_freezing():
		health.damage(FREEZE_DAMAGE_PER_SEC * delta, "cold")
	if temperature.current < 50.0:
		EventBus.hint.emit("cold", "Üşüyorsun! Kulübede, ateş başında ya da çukurda ısın. Kalın mont üşümeyi azaltır")


func _spend_energy(delta: float, jumped: bool) -> void:
	var moved := Vector2(physics.pos.x - _last_pos.x, physics.pos.z - _last_pos.z).length()
	_last_pos = physics.pos
	if health.is_dead:
		return
	var cost := moved * ENERGY_PER_METER
	if physics.gassing:
		cost += ENERGY_GAS_PER_SEC * delta
	if jumped:
		cost += ENERGY_JUMP
	if has_buff("stamina"):
		cost = 0.0
	cost *= energy_mult * (1.0 - 0.05 * Profile.skill("speed"))
	cost *= 1.0 + temperature.shiver() * 0.5  # Titreyen vücut daha çok yakar
	if needs.hunger < 20.0:
		cost *= 1.4
	if Profile.bag_weight() > Profile.bag_capacity() * 0.8:
		cost *= 1.25  # Ağır çanta
	energy.drain(cost)
	if energy.is_empty():
		health.damage(EXHAUSTION_DAMAGE_PER_SEC * delta, "exhaustion")
	if energy.current < 45.0:
		EventBus.hint.emit("tired", "Enerjin azalıyor: Besin ye ya da dur, in, dinlen")


func _handle_event(e: Dictionary) -> void:
	match e["type"]:
		"damage":
			health.damage(e["amount"] * float(Profile.helmet_model()["crash"]) * Profile.fall_resist(), e["source"])
		"crash":
			streak = 0
			_wear(6.0 if e["source"] == "obstacle" else 4.0)
			if needs.injury == "" and randf() < 0.35 * float(Profile.helmet_model()["crash"]):
				var kinds := ["leg", "arm", "head"]
				if Profile.helmet_model().get("no_head", false):
					kinds = ["leg", "arm"]
				var k: String = kinds[randi() % kinds.size()]
				needs.injure(k)
				if k == "head":
					health.damage(10.0, "injury")
				apply_loadout()
				EventBus.message.emit("Yaralandın: %s. Sargı ya da ilk yardım kullan" % NeedsComponent.injury_name(k))
				EventBus.hint.emit("injury", "Yaralıyken bacak: yavaşsın, kol: zayıf vurursun. Sargı ile iyileşir")
			EventBus.player_crashed.emit(e["source"])
		"trick":
			EventBus.trick_landed.emit(e["name"])
		"landed":
			EventBus.player_landed.emit(e["impact"])
		"air":
			_reward_jump(e["height"], e["speed"], e["halves"], e["flips"], e["grab"])


## Uyku ihtiyacını doldurur.
func rest_sleep(hours: int) -> void:
	needs.rest(hours * 14.0)


## Tahta / kızak yıpranması.
func _wear(amount: float) -> void:
	var before := Profile.ride_durability()
	Profile.wear_ride(amount)
	var now := Profile.ride_durability()
	if before >= 30.0 and now < 30.0:
		EventBus.message.emit("%s yıprandı: kulübede tamir et" % Profile.ride_model()["name"])
		EventBus.hint.emit("wear", "Yıpranmış tahta daha az tutar. Kulübedeki tamir tezgâhında onar")


## Yükseklik, hız, dönüş ve seriye göre altın.
func _reward_jump(height: float, speed: float, halves: int, flips := 0, grab := false) -> void:
	var gold := Shop.jump_reward(height, speed, halves, streak + 1, flips)
	if grab:
		gold = int(round(gold * 1.5))
	# Kombo: aynı zıplamada dönüş + takla + grab
	var kinds := int(halves >= 1) + int(flips > 0) + int(grab)
	var combo_name := ""
	if kinds >= 3:
		gold = int(round(gold * 2.5))
		combo_name = "SÜPER KOMBO x2.5"
	elif kinds == 2:
		gold = int(round(gold * 1.5))
		combo_name = "KOMBO x1.5"
	# Zincir: hareketli inişler 5 sn içinde art arda gelirse çarpan büyür
	if kinds >= 1 and gold > 0:
		chain = chain + 1 if _t_since_trick < 5.0 else 1
		_t_since_trick = 0.0
		if chain >= 2:
			gold = int(round(gold * minf(1.0 + 0.25 * (chain - 1), 3.0)))
	gold = int(round(gold * (1.0 + 0.1 * Profile.skill("acrobat"))))
	if has_buff("gold2"):
		gold *= 2
	if gold <= 0:
		return
	streak += 1
	Profile.add_gold(gold)
	var record := Profile.record_jump(height)
	var parts: Array[String] = ["%.1f m" % (floorf(height * 10.0) / 10.0)]
	if halves > 0:
		parts.append("%d°" % (halves * 180))
	if flips > 0:
		parts.append("takla x%d" % flips)
	if grab and gold > 0:
		parts.append("grab")
	if streak >= 2:
		parts.append("seri x%d" % streak)
	if combo_name != "":
		parts.append(combo_name)
	if chain >= 2 and kinds >= 1:
		parts.append("ZİNCİR x%.2f" % minf(1.0 + 0.25 * (chain - 1), 3.0))
	if record:
		parts.append("REKOR")
	EventBus.jump_rewarded.emit(gold, height, "  ·  ".join(parts))


## Telefon eğimi ile dönüş (-1..1). Kalibrasyon: eğme başlangıcı yatay kabul.
func tilt_steer() -> float:
	var g := Input.get_gravity()
	if g.length() < 1.0:
		return 0.0
	var v := clampf(g.y / 4.5, -1.0, 1.0)
	if absf(v) < 0.08:
		v = 0.0
	return -v if Profile.tilt_invert else v


func _downhill_heading() -> float:
	var n := terrain.normal(physics.pos.x, physics.pos.z)
	return atan2(n.x, n.z) if Vector2(n.x, n.z).length() > 0.01 else 0.0


func _update_sound(delta: float) -> void:
	var spd := physics.speed() if mounted else 0.0
	var k := 1.0 - exp(-6.0 * delta)
	_wind.volume_db = lerpf(_wind.volume_db, clampf(-20.0 + spd * 0.5, -20.0, -6.0), k)
	var sliding := mounted and physics.grounded and not physics.is_crashed() and spd > 2.0
	var target := clampf(-22.0 + spd * 0.6 + (6.0 if physics.braking else 0.0), -22.0, -3.0) if sliding else -60.0
	_slide.volume_db = lerpf(_slide.volume_db, target, k)
	_slide.pitch_scale = clampf(0.8 + spd / 40.0, 0.8, 1.5)


# ---------------------------------------------------------------- Görsel

func _update_visual(delta: float, steer: float) -> void:
	global_position = physics.pos
	var target_up := physics.ground_normal if (physics.grounded and mounted) else Vector3.UP
	_up = _up.lerp(target_up, 1.0 - exp(-10.0 * delta)).normalized()
	var fwd := physics.forward_flat()
	var z := (fwd - _up * fwd.dot(_up)).normalized()
	var x := _up.cross(z).normalized()
	global_transform.basis = Basis(x, _up, z)
	if mounted and not physics.grounded and absf(physics.air_flip) > 0.001:
		# Takla: gövde ve tahta yan eksen etrafında döner.
		global_transform.basis = global_transform.basis * Basis(Vector3.RIGHT, physics.air_flip)

	var k := 1.0 - exp(-8.0 * delta)
	var spd := physics.speed()
	var down := physics.is_crashed() or health.is_dead
	# Hızlanırken öne eğilip çömelir, frende geriye yaslanır, dönüşte yana yatar.
	var lean_t := -steer * 0.35 * clampf(spd / 12.0, 0.2, 1.0) if physics.grounded and mounted else 0.0
	var pitch_t := 0.0
	var crouch_t := 0.0
	if mounted and not down:
		if physics.gassing:
			pitch_t = 0.35
			crouch_t = 0.22
		elif physics.braking:
			pitch_t = -0.35
			crouch_t = 0.1
		elif not physics.grounded:
			crouch_t = 0.25
		else:
			crouch_t = clampf(spd / 30.0, 0.0, 0.15)
	_lean = lerpf(_lean, lean_t, k)
	_pitch = lerpf(_pitch, pitch_t, k)
	_crouch = lerpf(_crouch, crouch_t, k)
	_fall_tilt = lerpf(_fall_tilt, 1.35 if down else 0.0, 1.0 - exp(-9.0 * delta))

	var sled := Profile.riding_sled()
	var ski := Profile.riding_ski()
	if mounted and ski:
		# Kayakta: yüzü ileri, dizler bükük; dönüşte yana yatar.
		var grab_c := 0.35 if physics.grabbing else 0.0
		_rider.position = Vector3(0, -_crouch - grab_c, 0)
		_rider.rotation = Vector3(-_lean * 0.9 + _fall_tilt, -PI * 0.5, -_pitch * 0.6)
	elif mounted and sled:
		# Kızakta oturur, yüzü ileri bakar.
		_rider.position = Vector3(0, -0.42 - _crouch * 0.3, -0.1)
		_rider.rotation = Vector3(-_lean * 0.8 + _fall_tilt, -PI * 0.5, -_pitch * 0.4)
	elif mounted:
		_rider.position = Vector3(0, -_crouch - (0.35 if physics.grabbing else 0.0), 0)
		_rider.rotation = Vector3(_pitch, 0.0, _lean + _fall_tilt)
	else:
		# İnmiş: ayakta yürür (adımlar IK ile). Tahta / kızak bırakıldığı yerde.
		_rider.position = Vector3.ZERO
		_rider.rotation = Vector3(0, -PI * 0.5, _fall_tilt)
		_ride_root.global_transform = _parked

	_tool.visible = action != "" or _attack_anim > 0.0
	_shovel_mesh.visible = action == "dig"
	_axe_mesh.visible = action == "chop"
	_weapon_mesh.visible = action == "" and _attack_anim > 0.0
	if action != "":
		_tool.rotation.x = -PI * 0.5 + sin(Time.get_ticks_msec() * 0.009) * 0.5
	_pose_body(delta, down)

	if _lamp and day_night:
		_lamp.visible = day_night.night_factor() > 0.4 or storm > 0.5
	_spray.emitting = mounted and physics.grounded and not physics.is_crashed() \
		and (physics.braking or physics.lateral_speed > 1.5 or spd > 14.0)


func _build_visual() -> void:
	var wood := ModelKit.pbr("wood", Color(0.55, 0.33, 0.16))
	var metal := ModelKit.pbr("metal", Color(0.6, 0.62, 0.66))
	var rubber := ModelKit.pbr("rubber", Color(0.1, 0.1, 0.12))

	# Sürüş aracı: inince bırakıldığı yerde kalır.
	_ride_root = Node3D.new()
	_ride_root.name = "Ride"
	add_child(_ride_root)
	_board = ModelKit.part(_ride_root, ModelKit.ellipsoid(Vector3(0.15, 0.025, 0.78), 20), ModelKit.pbr("plastic", Color.WHITE).duplicate(), Vector3(0, 0.03, 0))
	for bz in [-0.27, 0.27]:
		ModelKit.part(_board, ModelKit.box(Vector3(0.2, 0.05, 0.1)), rubber, Vector3(0, 0.04, bz), Vector3.ZERO, true)
		ModelKit.part(_board, ModelKit.box(Vector3(0.2, 0.1, 0.02)), rubber, Vector3(0, 0.08, bz - 0.06), Vector3.ZERO, true)

	_sled = Node3D.new()
	_ride_root.add_child(_sled)
	for side in [-0.3, 0.3]:
		ModelKit.part(_sled, ModelKit.limb(0.025, 0.025, 1.6), metal, Vector3(side, 0.03, 0.8), Vector3(PI * 0.5, 0, 0))
		ModelKit.part(_sled, ModelKit.limb(0.03, 0.03, 0.2), metal, Vector3(side, 0.03, 0.8), Vector3(-0.6, 0, 0))
		for pz in [-0.5, 0.5]:
			ModelKit.part(_sled, ModelKit.limb(0.025, 0.025, 0.16), wood, Vector3(side, 0.2, pz))
	for k in 5:
		ModelKit.part(_sled, ModelKit.box(Vector3(0.72, 0.035, 0.22)), wood, Vector3(0, 0.22, -0.55 + k * 0.27))
	_sled.visible = false

	# Kayak: uçları kalkık iki kayak
	_skis = Node3D.new()
	_ride_root.add_child(_skis)
	var ski_mat := ModelKit.pbr("plastic", Color(0.15, 0.45, 0.85))
	for side in [-0.16, 0.16]:
		ModelKit.part(_skis, ModelKit.ellipsoid(Vector3(0.045, 0.015, 0.85)), ski_mat, Vector3(side, 0.02, 0.0))
		ModelKit.part(_skis, ModelKit.ellipsoid(Vector3(0.045, 0.015, 0.14)), ski_mat, Vector3(side, 0.07, 0.88), Vector3(-0.6, 0, 0))
		ModelKit.part(_skis, ModelKit.box(Vector3(0.1, 0.06, 0.16)), rubber, Vector3(side, 0.05, 0.05), Vector3.ZERO, true)
	_skis.visible = false

	# Sürücü: IK iskeletli insan modeli (yüzü sürücünün +X yönüne)
	_rider = Node3D.new()
	_rider.name = "Rider"
	add_child(_rider)
	_body = Humanoid.new()
	_body.rotation.y = PI * 0.5
	_rider.add_child(_body)
	_body.build({"unique": true, "goggles": true, "pack": true})
	_jacket_mat = _body.mats["jacket"]
	_hat_mat = _body.mats["hat"]

	# Elde tutulan alet (kürek / balta / silah): sağ elde, ileri uzanır
	_tool = Node3D.new()
	_tool.rotation.x = -PI * 0.5
	_body.hands[1].add_child(_tool)
	var handle := ModelKit.limb(0.022, 0.022, 0.85)
	_shovel_mesh = Node3D.new()
	_tool.add_child(_shovel_mesh)
	ModelKit.part(_shovel_mesh, handle, wood, Vector3(0, 0.15, 0))
	ModelKit.part(_shovel_mesh, ModelKit.box(Vector3(0.22, 0.28, 0.02)), metal, Vector3(0, -0.75, 0))
	_axe_mesh = Node3D.new()
	_tool.add_child(_axe_mesh)
	ModelKit.part(_axe_mesh, handle, wood, Vector3(0, 0.15, 0))
	ModelKit.part(_axe_mesh, ModelKit.box(Vector3(0.04, 0.14, 0.22)), metal, Vector3(0, -0.6, 0.08))
	_weapon_mesh = Node3D.new()
	_tool.add_child(_weapon_mesh)
	ModelKit.part(_weapon_mesh, ModelKit.limb(0.03, 0.04, 1.2), wood, Vector3(0, 0.3, 0))
	_tool.visible = false

	# Kask feneri: gece ve fırtınada yanar
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.95, 0.8)
	_lamp.light_energy = 3.0
	_lamp.spot_range = 28.0
	_lamp.spot_angle = 32.0
	_lamp.position = Vector3(0, 1.7, 0.2)
	_lamp.rotation_degrees = Vector3(-12.0, 180.0, 0.0)
	_lamp.visible = false
	add_child(_lamp)

	# Soğukta nefes buharı
	_breath = GraphicsFX.particles(6, 1.4, PackedColorArray([Color(0.9, 0.93, 1.0, 0.35), Color(0.9, 0.93, 1.0, 0.0)]), 0.35)
	_breath.direction = Vector3(0, 0.2, 1)
	_breath.spread = 15.0
	_breath.initial_velocity_min = 0.4
	_breath.initial_velocity_max = 0.8
	_breath.gravity = Vector3(0, 0.15, 0)
	_breath.scale_amount_min = 0.5
	_breath.scale_amount_max = 1.6
	_breath.position = Vector3(0, 0.08, 0.14)
	_body.head.add_child(_breath)
	_spray = CPUParticles3D.new()
	_spray.amount = 40
	_spray.lifetime = 0.6
	_spray.emitting = false
	_spray.local_coords = false
	_spray.direction = Vector3(0, 1, -0.4)
	_spray.spread = 35.0
	_spray.initial_velocity_min = 1.5
	_spray.initial_velocity_max = 3.5
	_spray.gravity = Vector3(0, -6, 0)
	_spray.scale_amount_min = 0.4
	_spray.scale_amount_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	_spray.color_ramp = fade
	var flake := QuadMesh.new()
	flake.size = Vector2(0.16, 0.16)
	var dot := Gradient.new()
	dot.set_color(0, Color(1, 1, 1, 1))
	dot.set_color(1, Color(1, 1, 1, 0))
	var dot_tex := GradientTexture2D.new()
	dot_tex.gradient = dot
	dot_tex.fill = GradientTexture2D.FILL_RADIAL
	dot_tex.fill_from = Vector2(0.5, 0.5)
	dot_tex.fill_to = Vector2(1.0, 0.5)
	dot_tex.width = 32
	dot_tex.height = 32
	var flake_mat := StandardMaterial3D.new()
	flake_mat.albedo_texture = dot_tex
	flake_mat.vertex_color_use_as_albedo = true
	flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flake.material = flake_mat
	_spray.mesh = flake
	_spray.position = Vector3(0, 0.05, -0.6)
	add_child(_spray)


# ---------------------------------------------------------------- Seviye / güçlendirme

## Silah + eldiven + seviye + GÜÇ güçlendirmesi.
func attack_damage(base: int) -> int:
	var d := base + int(Profile.gloves_model()["dmg"]) + Profile.bonus_damage()
	if has_buff("power"):
		d = int(ceil(d * 1.1)) + 1
	return d


var buffs := {}
var _xp_dist := 0.0


func has_buff(kind: String) -> bool:
	return buffs.get(kind, 0.0) > 0.0


func add_buff(kind: String) -> void:
	var fresh := not has_buff(kind)
	buffs[kind] = Buffs.DURATION
	if fresh:
		apply_loadout()
	Sfx.play("pickup", -1.0, 0.1)
	EventBus.message.emit("%s  (%d sn)" % [Buffs.KINDS[kind]["name"], int(Buffs.DURATION)])
	EventBus.buff_picked.emit(kind)


func _tick_buffs(delta: float) -> void:
	if buffs.is_empty():
		return
	var ended := false
	for k in buffs.keys():
		buffs[k] -= delta
		if buffs[k] <= 0.0:
			buffs.erase(k)
			ended = true
	if ended:
		apply_loadout()


## HUD için: "HIZ 12 · KALKAN 4"
func buff_text() -> String:
	var parts: Array[String] = []
	for k in buffs:
		parts.append("%s %d" % [Buffs.KINDS[k]["short"], int(ceil(buffs[k]))])
	return "  ·  ".join(parts)


## Kombo zinciri
var chain := 0
var _t_since_trick := 99.0


# ---------------------------------------------------------------- IK duruşu

## Bacaklar sürüş aracına/zemine, eller hedefe IK ile uzanır; baş gidiş yönüne bakar.
func _pose_body(delta: float, down: bool) -> void:
	if down:
		return
	var b := _body
	var fwd := b.global_basis.z.normalized()
	var side_x := b.global_basis.x.normalized()
	var up := b.global_basis.y.normalized()
	if mounted:
		var ski := Profile.riding_ski()
		var sled := Profile.riding_sled()
		var ride: Node3D = _skis if ski else (_sled if sled else _board)
		var rt := ride.global_transform
		b.hips.position.y = Humanoid.HIP_Y - (0.0 if sled else 0.1)
		for s in 2:
			var foot: Vector3
			if ski:
				foot = rt * Vector3(-0.16 if s == 0 else 0.16, 0.08, 0.05)
			elif sled:
				foot = rt * Vector3(-0.18 if s == 0 else 0.18, 0.3, 0.6)
			else:
				foot = rt * Vector3(0, 0.08, 0.27 if s == 0 else -0.27)
			b.leg_to(s, foot, foot + fwd + up * 0.3)
	else:
		b.walk(delta, physics.vel.length(), terrain.height)

	var chest := b.spine.global_position + up * 0.38
	var t := Time.get_ticks_msec() * 0.001
	for s in 2:
		var sd := side_x * (s * 2 - 1)
		var target: Vector3
		if action != "" or _attack_anim > 0.0:
			# İki elle alet/silah: önde yay çizerek sallanır
			var sw := sin(t * 9.0) * 0.5 if action != "" else lerpf(-1.0, 1.2, 1.0 - _attack_anim / 0.3)
			target = chest + fwd * 0.42 + up * (sw * 0.35 - 0.1) + sd * 0.05
		elif physics.grabbing and s == 1:
			target = _ride_root.global_transform * Vector3(0.14, 0.05, 0.0)
		elif mounted:
			var br := 0.25 if physics.braking else 0.0
			target = b.shoulder(s) + sd * 0.42 - up * (0.3 - br) + fwd * (0.12 - br)
		else:
			continue  # Yürürken kollar walk() içinde
		b.arm_to(s, target, b.shoulder(s) - fwd * 0.4 - up * 0.3)
	var look := physics.pos + Vector3(physics.vel.x, 0.0, physics.vel.z).normalized() * 12.0 + Vector3(0, 1.5, 0)
	IK.look(b.head, look, 1.3, clampf(delta * 6.0, 0.0, 1.0))
