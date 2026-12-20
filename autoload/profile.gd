extends Node
## Kalıcı oyuncu profili: altın, çanta, ekipman, geliştirmeler, açık bölümler,
## rekorlar, ipuçları ve ayarlar. user://profile.cfg dosyasına kaydedilir.

signal changed

const PATH := "user://profile.cfg"

var gold := 0
## Çanta (oyun içi envanter bununla aynı sözlüğü kullanır).
var inventory := {}
## Sahip olunan modeller ve aletler: id -> true
var owned := {}
## Kuşanılan modeller: yuva -> model id
var equipped := {}
var upgrades := {}
## Kulübe sandığı (tüm kulübelerde ortak).
var stash := {}
var stars := {}
var achievements := {}
var stats := {}
var daily := {}
## Sürüş modeli dayanıklılığı: model id -> 0..100
var durability := {}
## Açılmış en yüksek bölüm (0 tabanlı).
var unlocked := 0
var best_jump := 0.0
## Karakter seviyesi (1–20) ve mevcut seviyedeki XP.
var level := 1
## Yolculuk: en iyi süreler ("j0t" -> sn) ve biten bölümler ("0" -> true).
var journey_best := {}
## Zor mod: güçlü hayvanlar, az eşya, iki kat altın.
var hard := false
## Yetenek ağacı: dal -> seviye (0..5). Her karakter seviyesi 1 puan.
var skills := {}
const SKILL_MAX := 5
const SKILLS := {
	"hunter": {"name": "Avcılık", "desc": "Av altını +%10/seviye · 2. ve 4. seviyede saldırı +1"},
	"endurance": {"name": "Dayanıklılık", "desc": "Can +6/seviye · Üşüme -%8/seviye"},
	"speed": {"name": "Hız", "desc": "Gaz +%4 · Azami hız +%3 · Enerji harcama -%5 (seviye başı)"},
	"acrobat": {"name": "Akrobasi", "desc": "Havada dönüş +%6 · Zıplama altını +%10 · İniş toleransı artar"},
}
const SKILL_RESET_PRICE := 100
var journey_done := {}
var xp := 0
const MAX_LEVEL := 20
## Testler için XP kazanımını kapatır.
var xp_enabled := true
var best_distance := 0.0
var hints_seen := {}
var hints_on := true
var sound_on := true
var vibrate_on := true
var music_on := true
## 0 düşük, 1 orta, 2 yüksek
var graphics := 1
var tilt := false
var tilt_invert := false
## 0 küçük, 1 normal, 2 büyük
var button_size := 1
var left_handed := false
## Kozmetik: parça -> seçili renk indeksi; sahip olunanlar "parça:indeks"
var cosmetics := {"jacket": 0, "hat": 0, "board": 0}
var cosmetics_owned := {}
## Testlerde false: diske yazılmaz.
var persist := true

var _dirty := false
var _save_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if "--autoplay" in args or "--scenario" in args or "--yetitest" in args or "--shots2" in args or "--menutest" in args:
		persist = false
	_defaults()
	if persist:
		_load()
	_apply_sound()


func _defaults() -> void:
	gold = 0
	inventory = {ItemDB.FOOD: 2, ItemDB.MEDKIT: 0, ItemDB.LIGHTER: 1, ItemDB.WOOD: 1, ItemDB.MEAT: 0}
	owned = {"board_wood": true, "jacket_thin": true, "weapon_stick": true, "shovel": true, "helmet_none": true, "gloves_none": true}
	equipped = Shop.DEFAULTS.duplicate()
	upgrades = {"energy": 0, "power": 0, "axe": 0, "shovel": 0, "bag": 0}
	stash = {}
	durability = {}
	stars = {}
	achievements = {}
	stats = {}
	daily = {}
	unlocked = 0
	best_jump = 0.0
	level = 1
	xp = 0
	hints_seen = {}
	hints_on = true
	sound_on = true
	vibrate_on = true
	music_on = true
	graphics = 1
	tilt = false
	tilt_invert = false
	button_size = 1
	left_handed = false
	cosmetics = {"jacket": 0, "hat": 0, "board": 0}
	cosmetics_owned = {}
	journey_best = {}
	skills = {"hunter": 0, "endurance": 0, "speed": 0, "acrobat": 0}
	journey_done = {}


## Kaydedilen alanlar. Sözlükler mevcut sözlüğe birleştirilir.
const _DICT_KEYS := ["skills", "journey_best", "journey_done", "inventory", "owned", "equipped", "upgrades", "stash", "stars", "achievements", "stats",
	"durability", "hints_seen", "cosmetics", "cosmetics_owned"]
const _VALUE_KEYS := ["gold", "daily", "unlocked", "best_jump", "level", "xp", "best_distance", "hints_on",
	"hard", "sound_on", "vibrate_on", "music_on", "graphics", "tilt", "tilt_invert", "button_size", "left_handed"]


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	_from_cfg(cfg)


func _from_cfg(cfg: ConfigFile) -> void:
	for k: String in _DICT_KEYS:
		_merge(get(k), cfg.get_value("p", k, {}))
	for k: String in _VALUE_KEYS:
		set(k, cfg.get_value("p", k, get(k)))
	_migrate_old()


func _to_cfg() -> ConfigFile:
	var cfg := ConfigFile.new()
	for k: String in _DICT_KEYS + _VALUE_KEYS:
		cfg.set_value("p", k, get(k))
	return cfg


# ---------------------------------------------------------------- Yedek kodu

const CODE_PREFIX := "KIZAK1:"


## Tüm ilerlemeyi tek satırlık bir koda çevirir (telefon değişince geri yüklenir).
func export_code() -> String:
	var raw := _to_cfg().encode_to_text().to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_GZIP)
	return CODE_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(packed)


## Koddan ilerlemeyi yükler. Başarılıysa true.
func import_code(code: String) -> bool:
	code = code.strip_edges().replace("\n", "").replace(" ", "")
	if not code.begins_with(CODE_PREFIX):
		return false
	var parts := code.substr(CODE_PREFIX.length()).split(":", false, 1)
	if parts.size() != 2 or not parts[0].is_valid_int():
		return false
	var packed := Marshalls.base64_to_raw(parts[1])
	if packed.is_empty():
		return false
	var raw := packed.decompress(int(parts[0]), FileAccess.COMPRESSION_GZIP)
	var cfg := ConfigFile.new()
	if raw.is_empty() or cfg.parse(raw.get_string_from_utf8()) != OK or not cfg.has_section_key("p", "gold"):
		return false
	_defaults()
	_from_cfg(cfg)
	_apply_sound()
	save_now()
	changed.emit()
	return true


## Eski sürüm kayıtlarını yeni model sistemine çevirir.
func _migrate_old() -> void:
	if owned.get("sled", false):
		owned["sled_wood"] = true
	owned.erase("sled")
	owned.erase("snowboard")
	for slot: String in Shop.DEFAULTS:
		owned[Shop.DEFAULTS[slot]] = true
		var id: String = equipped.get(slot, "")
		if not Shop.MODELS.has(id) or not owned.get(id, false):
			equipped[slot] = Shop.DEFAULTS[slot]
	for k in ["snowboard", "sled"]:
		upgrades.erase(k)


static func _merge(into: Dictionary, from: Dictionary) -> void:
	for k in from:
		into[k] = from[k]


func save_now() -> void:
	_dirty = false
	if not persist:
		return
	_to_cfg().save(PATH)


## Değişikliği bildirir; kayıt toplu yapılır (sık disk yazımını önler).
func mark_changed() -> void:
	_dirty = true
	changed.emit()


func _process(delta: float) -> void:
	if _dirty:
		_save_timer += delta
		if _save_timer > 1.5:
			_save_timer = 0.0
			save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _dirty:
			save_now()


# ---------------------------------------------------------------- Kuşanılan

## Kuşanılan sürüş modelinin dayanıklılığı (0..100).
func ride_durability() -> float:
	return durability.get(equipped["ride"], 100.0)


func wear_ride(amount: float) -> void:
	var id: String = equipped["ride"]
	durability[id] = maxf(0.0, durability.get(id, 100.0) - amount)
	mark_changed()


func ride_model() -> Dictionary:
	return Shop.model(equipped["ride"])


func riding_sled() -> bool:
	return Shop.is_sled(equipped["ride"])


func riding_ski() -> bool:
	return Shop.is_ski(equipped["ride"])


func jacket_model() -> Dictionary:
	return Shop.model(equipped["jacket"])


func helmet_model() -> Dictionary:
	return Shop.model(equipped.get("helmet", "helmet_none"))


func gloves_model() -> Dictionary:
	return Shop.model(equipped.get("gloves", "gloves_none"))


func weapon_model() -> Dictionary:
	return Shop.model(equipped["weapon"])


# ---------------------------------------------------------------- Seviye

## Bir sonraki seviye için gereken XP.
func xp_needed(l: int = -1) -> int:
	if l < 0:
		l = level
	return 80 + 40 * l


func add_xp(amount: int) -> void:
	if level >= MAX_LEVEL or amount <= 0 or not xp_enabled:
		return
	xp += amount
	var up := false
	while level < MAX_LEVEL and xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		gold += 20 * level
		up = true
		EventBus.level_up.emit(level)
	if level >= MAX_LEVEL:
		xp = 0
	if up:
		mark_changed()
	else:
		_dirty = true


func _lv() -> int:
	return level - 1


## Seviye bonusları
func bonus_health() -> float:
	return 5.0 * _lv() + 6.0 * skill("endurance")


func bonus_energy() -> float:
	return 5.0 * _lv()


func bonus_damage() -> int:
	return _lv() / 4 + (1 if skill("hunter") >= 2 else 0) + (1 if skill("hunter") >= 4 else 0)


func jump_mult() -> float:
	return 1.0 + 0.015 * _lv()


## Düşme/çarpma hasarı çarpanı
func fall_resist() -> float:
	return 1.0 - 0.02 * _lv()


func skill(id: String) -> int:
	return int(skills.get(id, 0))


func skill_points() -> int:
	var spent := 0
	for k in skills:
		spent += int(skills[k])
	return maxi(0, level - 1 - spent)


func add_skill(id: String) -> bool:
	if skill_points() <= 0 or skill(id) >= SKILL_MAX:
		return false
	skills[id] = skill(id) + 1
	mark_changed()
	return true


func reset_skills() -> bool:
	if gold < SKILL_RESET_PRICE:
		return false
	gold -= SKILL_RESET_PRICE
	for k in skills:
		skills[k] = 0
	mark_changed()
	return true


func level_summary(l: int = -1) -> String:
	var keep := level
	if l > 0:
		level = l
	var t := "Can +%d · Enerji +%d · Saldırı +%d · Zıplama +%d%% · Düşme hasarı -%d%%" % [int(bonus_health()), int(bonus_energy()), bonus_damage(), int(round((jump_mult() - 1.0) * 100.0)), int(round((1.0 - fall_resist()) * 100.0))]
	level = keep
	return t


# ---------------------------------------------------------------- Altın

## Kazanç. Zor modda iki katı.
func add_gold(amount: int) -> void:
	if hard and amount > 0:
		amount *= 2
	gold += amount
	mark_changed()


func can_afford(price: int) -> bool:
	return gold >= price


func _pay(price: int) -> bool:
	if gold < price:
		EventBus.message.emit("Yetersiz altın (%d gerekli)" % price)
		return false
	gold -= price
	return true


# ---------------------------------------------------------------- Market

## Çanta kapasitesi (kg) ve dolu ağırlık.
func bag_capacity() -> float:
	return 20.0 + 10.0 * upgrade_level("bag")


func bag_weight() -> float:
	var w := 0.0
	for id: String in inventory:
		if ItemDB.ITEMS.has(id):
			w += ItemDB.weight(id) * inventory[id]
	return w


func can_carry(id: String, amount := 1) -> bool:
	return bag_weight() + ItemDB.weight(id) * amount <= bag_capacity() + 0.001


func buy_item(id: String) -> bool:
	if not can_carry(id):
		EventBus.message.emit("Çanta dolu: sandığa bırak ya da çantayı büyüt")
		return false
	if not _pay(Shop.item_price(id)):
		return false
	inventory[id] = inventory.get(id, 0) + 1
	mark_changed()
	EventBus.purchased.emit(id)
	return true


## Model ya da alet satın alır. Model alınınca hemen kuşanılır.
func buy(id: String) -> bool:
	if owned.get(id, false):
		return false
	var price: int = Shop.MODELS[id]["price"] if Shop.MODELS.has(id) else Shop.TOOLS[id]["price"]
	if not _pay(price):
		return false
	owned[id] = true
	if Shop.MODELS.has(id):
		equipped[Shop.MODELS[id]["slot"]] = id
	mark_changed()
	EventBus.purchased.emit(id)
	return true


func equip(id: String) -> void:
	if not owned.get(id, false) or not Shop.MODELS.has(id):
		return
	var slot: String = Shop.MODELS[id]["slot"]
	if equipped[slot] == id:
		return
	equipped[slot] = id
	mark_changed()


func upgrade_level(id: String) -> int:
	return upgrades.get(id, 0)


func upgrade(id: String) -> bool:
	var info: Dictionary = Shop.UPGRADES[id]
	var lvl := upgrade_level(id)
	if lvl >= info["max"]:
		return false
	if info.has("requires") and not owned.get(info["requires"], false):
		EventBus.message.emit("Önce %s satın al" % Shop.TOOLS[info["requires"]]["name"])
		return false
	if not _pay(Shop.upgrade_price(id, lvl)):
		return false
	upgrades[id] = lvl + 1
	mark_changed()
	EventBus.purchased.emit(id)
	return true


# ---------------------------------------------------------------- İlerleme

func unlock_level(index: int) -> void:
	if index > unlocked:
		unlocked = index
		mark_changed()


func record_jump(height: float) -> bool:
	if height > best_jump:
		best_jump = height
		mark_changed()
		return true
	return false


func record_distance(d: float) -> bool:
	if d > best_distance:
		best_distance = d
		mark_changed()
		return true
	return false


## İpucu daha önce gösterilmediyse true döner ve gösterildi olarak işaretler.
func take_hint(id: String) -> bool:
	if not hints_on or hints_seen.get(id, false):
		return false
	hints_seen[id] = true
	mark_changed()
	return true


func set_hints(on: bool) -> void:
	hints_on = on
	if on:
		hints_seen = {}
	mark_changed()


# ---------------------------------------------------------------- Ayarlar

func set_sound(on: bool) -> void:
	sound_on = on
	_apply_sound()
	mark_changed()


func set_vibrate(on: bool) -> void:
	vibrate_on = on
	mark_changed()


func _apply_sound() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), not sound_on)
	var mb := AudioServer.get_bus_index("Music")
	if mb >= 0:
		AudioServer.set_bus_mute(mb, not music_on)


## Kozmetik: renk paletleri (ilk renk bedava)
const COSMETIC_COLORS := {
	"jacket": [Color(0.95, 0.42, 0.08), Color(0.15, 0.45, 0.85), Color(0.85, 0.12, 0.18), Color(0.2, 0.6, 0.3), Color(0.55, 0.2, 0.7), Color(0.95, 0.85, 0.15)],
	"hat": [Color(0.95, 0.95, 0.97), Color(0.1, 0.1, 0.12), Color(0.9, 0.2, 0.2), Color(0.2, 0.75, 0.9), Color(0.95, 0.6, 0.1)],
	"board": [Color(0.8, 0.1, 0.15), Color(0.1, 0.6, 0.9), Color(0.15, 0.15, 0.18), Color(0.95, 0.75, 0.15), Color(0.3, 0.8, 0.4), Color(0.9, 0.3, 0.8)],
}
const COSMETIC_PRICE := 60


func cosmetic_color(part: String) -> Color:
	return COSMETIC_COLORS[part][cosmetics.get(part, 0)]


func has_cosmetic(part: String, idx: int) -> bool:
	return idx == 0 or cosmetics_owned.get("%s:%d" % [part, idx], false)


func buy_cosmetic(part: String, idx: int) -> bool:
	if not has_cosmetic(part, idx):
		if not _pay(COSMETIC_PRICE):
			return false
		cosmetics_owned["%s:%d" % [part, idx]] = true
		EventBus.purchased.emit("cosmetic")
	cosmetics[part] = idx
	mark_changed()
	return true


func set_music(on: bool) -> void:
	music_on = on
	_apply_sound()
	mark_changed()
