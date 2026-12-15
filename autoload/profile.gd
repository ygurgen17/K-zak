extends Node
## Kalıcı oyuncu profili: altın, çanta, ekipman, geliştirmeler, ayarlar.
## user://profile.cfg dosyasına kaydedilir; uygulama kapanınca kaybolmaz.

signal changed

const PATH := "user://profile.cfg"
const RIDES := ["snowboard", "sled"]

var gold := 0
## Çanta (oyun içi envanter bununla aynı sözlüğü kullanır).
var inventory := {}
var owned := {}
var upgrades := {}
var ride := "snowboard"
var sound_on := true
## Testlerde false: diske yazılmaz.
var persist := true

var _dirty := false
var _save_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if "--autoplay" in args or "--scenario" in args:
		persist = false
	_defaults()
	if persist:
		_load()
	_apply_sound()


func _defaults() -> void:
	gold = 0
	inventory = {ItemDB.FOOD: 2, ItemDB.MEDKIT: 0, ItemDB.LIGHTER: 1, ItemDB.WOOD: 1}
	owned = {"snowboard": true, "shovel": true, "sled": false, "axe": false}
	upgrades = {"energy": 0, "power": 0, "snowboard": 0, "sled": 0, "axe": 0, "shovel": 0}
	ride = "snowboard"
	sound_on = true


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	gold = cfg.get_value("p", "gold", gold)
	_merge(inventory, cfg.get_value("p", "inventory", {}))
	_merge(owned, cfg.get_value("p", "owned", {}))
	_merge(upgrades, cfg.get_value("p", "upgrades", {}))
	ride = cfg.get_value("p", "ride", ride)
	sound_on = cfg.get_value("p", "sound_on", sound_on)


static func _merge(into: Dictionary, from: Dictionary) -> void:
	for k in from:
		into[k] = from[k]


func save_now() -> void:
	_dirty = false
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("p", "gold", gold)
	cfg.set_value("p", "inventory", inventory)
	cfg.set_value("p", "owned", owned)
	cfg.set_value("p", "upgrades", upgrades)
	cfg.set_value("p", "ride", ride)
	cfg.set_value("p", "sound_on", sound_on)
	cfg.save(PATH)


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


# ---------------------------------------------------------------- Altın

func add_gold(amount: int) -> void:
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

func buy_item(id: String) -> bool:
	var price: int = Shop.item_price(id)
	if not _pay(price):
		return false
	inventory[id] = inventory.get(id, 0) + 1
	mark_changed()
	EventBus.purchased.emit(id)
	return true


func buy_equipment(id: String) -> bool:
	if owned.get(id, false):
		return false
	if not _pay(Shop.equipment_price(id)):
		return false
	owned[id] = true
	mark_changed()
	EventBus.purchased.emit(id)
	return true


func upgrade_level(id: String) -> int:
	return upgrades.get(id, 0)


func upgrade(id: String) -> bool:
	var info: Dictionary = Shop.UPGRADES[id]
	var lvl := upgrade_level(id)
	if lvl >= info["max"]:
		return false
	if info.has("requires") and not owned.get(info["requires"], false):
		EventBus.message.emit("Önce %s satın al" % Shop.EQUIPMENT[info["requires"]]["name"])
		return false
	if not _pay(Shop.upgrade_price(id, lvl)):
		return false
	upgrades[id] = lvl + 1
	mark_changed()
	EventBus.purchased.emit(id)
	return true


func select_ride(id: String) -> void:
	if not owned.get(id, false) or ride == id:
		return
	ride = id
	mark_changed()


# ---------------------------------------------------------------- Ayarlar

func set_sound(on: bool) -> void:
	sound_on = on
	_apply_sound()
	mark_changed()


func _apply_sound() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), not sound_on)
