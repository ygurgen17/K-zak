class_name CabinUI
extends Control
## Kulübe içi arayüzü: istasyonlar (şömine, yatak, ocak, satıcı, sandık,
## harita, dağcı, tamir, kayıt) ve çıkış.

signal exit_requested
signal sleep_requested(hours: int)
signal market_requested
signal save_requested

var player: Player
var quests: QuestTracker
var map_text: Callable

var _status: Label
var _title: Label
var _body: Label
var _actions: VBoxContainer
var _station := "fire"
var _offer := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", Hud._box(Color(0.06, 0.08, 0.13, 0.9), 14, 12))
	left.position = Vector2(16, 16)
	left.size = Vector2(250, 688)
	add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	left.add_child(lv)
	var t := Market._text("KULÜBE", 30)
	lv.add_child(t)
	for entry: Array in [["Şömine", "fire"], ["Yatak", "bed"], ["Ocak", "stove"], ["Satıcı", "shop"],
			["Sandık", "chest"], ["Harita", "map"], ["Yaşlı dağcı", "elder"], ["Tamir", "repair"], ["Kaydet", "save"]]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(0, 54)
		b.add_theme_font_size_override("font_size", 21)
		b.focus_mode = Control.FOCUS_NONE
		var id: String = entry[1]
		b.pressed.connect(func() -> void: _select(id))
		lv.add_child(b)
	var out := Button.new()
	out.text = "DIŞARI ÇIK"
	out.custom_minimum_size = Vector2(0, 60)
	out.add_theme_font_size_override("font_size", 22)
	out.add_theme_stylebox_override("normal", Hud._box(Color(0.6, 0.2, 0.15, 0.9), 10, 6))
	out.focus_mode = Control.FOCUS_NONE
	out.pressed.connect(func() -> void:
		Sfx.play("click", -6.0)
		exit_requested.emit())
	lv.add_child(out)

	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", Hud._box(Color(0.06, 0.08, 0.13, 0.88), 14, 18))
	right.position = Vector2(280, 16)
	right.size = Vector2(500, 420)
	add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	_status = Market._text("", 18, Color(0.75, 0.85, 1.0))
	rv.add_child(_status)
	_title = Market._text("", 28)
	rv.add_child(_title)
	_body = Market._text("", 19, Color(0.9, 0.9, 0.92))
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(460, 0)
	rv.add_child(_body)
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	rv.add_child(_actions)


func open() -> void:
	visible = true
	_offer = {}
	_select("fire")


func _process(_d: float) -> void:
	if not visible or player == null:
		return
	_status.text = "Can %d   ·   Enerji %d   ·   Sıcaklık %d   ·   Altın %d" % [
		int(player.health.current), int(player.energy.current), int(player.temperature.current), Profile.gold]


func _select(id: String) -> void:
	_station = id
	for c in _actions.get_children():
		c.queue_free()
	match id:
		"fire":
			_show("Şömine", "Burada hızla ısınır, dinlenir ve iyileşirsin. Hayvanlar ve Yeti kulübeye giremez.")
		"bed":
			_show("Yatak", "Uyurken zaman geçer; enerji, can ve uyku dolar. Gece uyumak en verimlisidir.")
			for h in [1, 4, 8]:
				_button("%d saat uyu" % h, func() -> void: sleep_requested.emit(h))
		"stove":
			_show("Ocak", "Pişmiş yemek daha çok enerji verir.\nEt: %d   ·   Konserve: %d" % [
				player.inventory.count(ItemDB.MEAT), player.inventory.count(ItemDB.FOOD)])
			_button("Et pişir ve ye (+60 enerji, +25 can)", func() -> void: _cook(ItemDB.MEAT, 60.0, 25.0))
			_button("Konserve ısıt ve ye (+45 enerji, +12 can)", func() -> void: _cook(ItemDB.FOOD, 45.0, 12.0))
			_button("Kar erit, matarayı doldur", func() -> void:
				player.melt_snow()
				_select("stove"))
			_button("Çay demle (termos)", func() -> void:
				player.brew_tea()
				_select("stove"))
		"shop":
			_show("Satıcı", "\"Hoş geldin yolcu. Neye ihtiyacın var?\"")
			_button("Markete göz at", func() -> void: market_requested.emit())
		"chest":
			_show("Sandık", "Eşyalarını burada saklayabilirsin; tüm kulübelerdeki sandıklar ortaktır.")
			for item: String in [ItemDB.FOOD, ItemDB.MEDKIT, ItemDB.MEAT, ItemDB.LIGHTER, ItemDB.WOOD]:
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 8)
				var l := Market._text("%s   çanta %d  ·  sandık %d" % [ItemDB.display_name(item), player.inventory.count(item), Profile.stash.get(item, 0)], 18)
				l.custom_minimum_size = Vector2(280, 0)
				row.add_child(l)
				row.add_child(_small("Bırak", func() -> void: _stash(item, true)))
				row.add_child(_small("Al", func() -> void: _stash(item, false)))
				_actions.add_child(row)
		"map":
			_show("Harita", map_text.call() if map_text.is_valid() else "")
		"elder":
			_elder()
		"repair":
			var d: float = Profile.durability.get(Profile.equipped["ride"], 100.0)
			_show("Tamir tezgâhı", "%s dayanıklılık: %%%d\nYıpranmış tahta / kızak daha az tutar ve yavaşlar." % [Profile.ride_model()["name"], int(d)])
			_button("2 odunla tamir et", func() -> void: _repair(true))
			_button("40 altınla tamir et", func() -> void: _repair(false))
		"save":
			_show("Kayıt defteri", "Oyunu kaydet: bayılırsan bu kulübeden devam edersin.")
			_button("Kaydet", func() -> void: save_requested.emit())


func _elder() -> void:
	if quests.active.is_empty():
		if _offer.is_empty():
			_offer = quests.offer(int(Time.get_ticks_msec() / 1000) + int(player.physics.pos.z))
		_show("Yaşlı dağcı", "\"Dağda tek başına zor, evlat. Bana bir iyilik yaparsan ödüllendiririm.\"\n\nGörev: %s\nÖdül: %d altın" % [_offer["text"], _offer["reward"]])
		_button("Görevi kabul et", func() -> void:
			quests.accept(_offer)
			_offer = {}
			_select("elder"))
	else:
		var done: bool = quests.is_done() or (quests.active["id"] == "wood" and player.inventory.count(ItemDB.WOOD) >= int(quests.active["need"]))
		_show("Yaşlı dağcı", "\"%s\"\n\n%s" % ["Aferin! Ödülünü hak ettin." if done else "Görevin hâlâ sürüyor.", quests.status_text()])
		if done:
			_button("Teslim et (+%d altın)" % quests.active["reward"], func() -> void:
				quests.turn_in(player)
				_select("elder"))


func _cook(item: String, energy: float, health: float) -> void:
	if not player.inventory.take(item):
		EventBus.message.emit("%s yok" % ItemDB.display_name(item))
		return
	player.energy.restore(energy)
	player.health.heal(health)
	player.needs.eat(energy)
	Sfx.play("eat", -3.0)
	EventBus.message.emit("Afiyet olsun: +%d enerji, +%d can" % [int(energy), int(health)])
	_select("stove")


func _stash(item: String, deposit: bool) -> void:
	if deposit:
		if player.inventory.take(item):
			Profile.stash[item] = Profile.stash.get(item, 0) + 1
	elif Profile.stash.get(item, 0) > 0:
		Profile.stash[item] -= 1
		player.inventory.add(item)
	Profile.mark_changed()
	Sfx.play("click", -6.0)
	_select("chest")


func _repair(with_wood: bool) -> void:
	var id: String = Profile.equipped["ride"]
	if Profile.durability.get(id, 100.0) >= 100.0:
		EventBus.message.emit("Zaten sağlam")
		return
	if with_wood:
		if player.inventory.count(ItemDB.WOOD) < 2:
			EventBus.message.emit("2 odun gerekli")
			return
		player.inventory.take(ItemDB.WOOD)
		player.inventory.take(ItemDB.WOOD)
	elif not Profile._pay(40):
		return
	Profile.durability[id] = 100.0
	Profile.mark_changed()
	Sfx.play("chop", -2.0)
	EventBus.message.emit("Tamir edildi")
	_select("repair")


func _show(title: String, body: String) -> void:
	_title.text = title
	_body.text = body


func _button(text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 19)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	_actions.add_child(b)


func _small(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(80, 42)
	b.add_theme_font_size_override("font_size", 17)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b
