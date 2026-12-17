class_name Market
extends Control
## Market ekranı: çanta eşyaları, ekipman ve geliştirmeler altınla alınır.

signal closed

var _gold_label: Label
var _list: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Hud._box(Color(0.08, 0.11, 0.18, 0.97), 18, 20))
	panel.anchor_left = 0.08
	panel.anchor_right = 0.92
	panel.anchor_top = 0.05
	panel.anchor_bottom = 0.95
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)

	var header := HBoxContainer.new()
	v.add_child(header)
	var title := _text("MARKET", 34)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_gold_label = _text("", 28, Color(1.0, 0.82, 0.25))
	header.add_child(_gold_label)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(24, 0)
	header.add_child(spacer)
	var close := Button.new()
	close.text = "Kapat"
	close.custom_minimum_size = Vector2(140, 52)
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(func() -> void:
		Sfx.play("click", -6.0)
		visible = false
		closed.emit())
	header.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)

	Profile.changed.connect(func() -> void:
		if visible:
			_refresh())


func open() -> void:
	visible = true
	_refresh()


func _refresh() -> void:
	_gold_label.text = "Altın: %d" % Profile.gold
	for c in _list.get_children():
		c.queue_free()

	_section("Çanta")
	for id: String in Shop.ITEM_PRICES:
		var price: int = Shop.item_price(id)
		_row(ItemDB.display_name(id), "Sende: %d" % Profile.inventory.get(id, 0),
			"Al  %d" % price, Profile.can_afford(price), func() -> void: Profile.buy_item(id))

	for slot: String in Shop.SLOTS:
		_section(Shop.SLOTS[slot])
		for id in Shop.models_in(slot):
			var m: Dictionary = Shop.MODELS[id]
			var owned: bool = Profile.owned.get(id, false)
			if owned:
				var using: bool = Profile.equipped[slot] == id
				_row(m["name"], m["desc"], "Kullanılıyor" if using else "Kullan", not using,
					func() -> void: Profile.equip(id))
			else:
				var price: int = m["price"]
				_row(m["name"], m["desc"], "Al  %d" % price, Profile.can_afford(price),
					func() -> void: Profile.buy(id))

	_section("Aletler")
	for id: String in Shop.TOOLS:
		var t: Dictionary = Shop.TOOLS[id]
		if Profile.owned.get(id, false):
			_row(t["name"], t["desc"], "Sende", false, Callable())
		else:
			var price: int = t["price"]
			_row(t["name"], t["desc"], "Al  %d" % price, Profile.can_afford(price),
				func() -> void: Profile.buy(id))

	_section("Görünüm")
	var names := {"jacket": ["Turuncu", "Mavi", "Kırmızı", "Yeşil", "Mor", "Sarı"],
		"hat": ["Beyaz", "Siyah", "Kırmızı", "Turkuaz", "Turuncu"],
		"board": ["Kırmızı", "Mavi", "Siyah", "Altın", "Yeşil", "Pembe"]}
	var parts := {"jacket": "Mont rengi", "hat": "Kask rengi", "board": "Tahta rengi"}
	for part: String in parts:
		for i in Profile.COSMETIC_COLORS[part].size():
			var owned := Profile.has_cosmetic(part, i)
			var using: bool = Profile.cosmetics.get(part, 0) == i
			var label := "Kullanılıyor" if using else ("Kullan" if owned else "Al  %d" % Profile.COSMETIC_PRICE)
			_row("%s: %s" % [parts[part], names[part][i]], "Sadece görünüm", label,
				not using and (owned or Profile.can_afford(Profile.COSMETIC_PRICE)),
				func() -> void: Profile.buy_cosmetic(part, i))

	_section("Geliştirme")
	for id: String in Shop.UPGRADES:
		var up: Dictionary = Shop.UPGRADES[id]
		var lvl := Profile.upgrade_level(id)
		var maxl: int = up["max"]
		var sub := "%s   ·   Seviye %d/%d" % [up["desc"], lvl, maxl]
		if lvl >= maxl:
			_row(up["name"], sub, "MAKS", false, Callable())
		elif up.has("requires") and not Profile.owned.get(up["requires"], false):
			_row(up["name"], sub, "Önce satın al", false, Callable())
		else:
			var price: int = Shop.upgrade_price(id, lvl)
			_row(up["name"], sub, "Geliştir  %d" % price, Profile.can_afford(price),
				func() -> void: Profile.upgrade(id))


func _section(text: String) -> void:
	var l := _text(text, 24, Color(0.6, 0.8, 1.0))
	_list.add_child(l)


func _row(title: String, sub: String, btn_text: String, enabled: bool, action: Callable) -> void:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", Hud._box(Color(1, 1, 1, 0.06), 10, 10))
	_list.add_child(row)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	row.add_child(h)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(info)
	info.add_child(_text(title, 22))
	var s := _text(sub, 16, Color(0.75, 0.8, 0.88))
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(s)
	var b := Button.new()
	b.text = btn_text
	b.custom_minimum_size = Vector2(210, 52)
	b.add_theme_font_size_override("font_size", 20)
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		b.pressed.connect(action)
	h.add_child(b)


static func _text(t: String, size: int, color := Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
