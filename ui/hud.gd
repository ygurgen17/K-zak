class_name Hud
extends CanvasLayer
## Oyun arayüzü: can, hız, rakım/kalan mesafe, süre, numara bildirimleri,
## yükleme ekranı, duraklatma ve oyun sonu panelleri.

signal restart_requested
signal level_requested(index: int)

var touch: TouchControls

var _player: Player
var _terrain: TerrainGen
var _time := 0.0

var _game_root: Control
var _health_bar: ProgressBar
var _health_label: Label
var _energy_bar: ProgressBar
var _energy_label: Label
var _slots := {}  # item id -> Button
var _mount_btn: Button
var _toast: Label
var _toast_tween: Tween
var _speed_label: Label
var _info_label: Label
var _trick_label: Label
var _flash: ColorRect
var _loading: Control
var _loading_bar: ProgressBar
var _pause_panel: Control
var _end_panel: Control
var _end_title: Label
var _end_body: Label
var _trick_tween: Tween
var _level_label: Label
var _gold_label: Label
var _work_bar: Control
var _work_progress: ProgressBar
var _work_label: Label
var _rest_label: Label
var _settings_panel: Control
var _sound_btn: Button
var market: Market


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	EventBus.trick_landed.connect(_on_trick)
	EventBus.message.connect(_show_toast)
	EventBus.item_picked.connect(func(id: String, amount: int) -> void: _show_toast("+%d %s" % [amount, ItemDB.display_name(id)]))
	EventBus.player_damaged.connect(_on_damaged)
	EventBus.player_crashed.connect(func(_s: String) -> void: _show_trick("Düştün!", Color(1.0, 0.55, 0.45)))
	Profile.changed.connect(_refresh_gold)


func bind(player: Player, terrain: TerrainGen) -> void:
	_player = player
	_terrain = terrain
	player.health.changed.connect(_on_health_changed)
	_on_health_changed(player.health.current, player.health.max_health)
	player.energy.changed.connect(_on_energy_changed)
	_on_energy_changed(player.energy.current, player.energy.max_energy)
	player.inventory.changed.connect(_refresh_slots)
	_refresh_slots()
	player.mounted_changed.connect(func(m: bool) -> void: touch.visible = m)
	_game_root.visible = true


func set_time(t: float) -> void:
	_time = t


func set_loading(progress: float) -> void:
	_loading_bar.value = progress * 100.0


func hide_loading() -> void:
	_loading.visible = false


func set_level_name(text: String) -> void:
	_level_label.text = text


## Oyun sonu paneli. buttons: [[metin, Callable], ...]
func show_end(title: String, body: String, buttons: Array) -> void:
	touch.visible = false
	var box: VBoxContainer = _end_panel.get_meta("box")
	for c in box.get_children():
		if c is Button:
			c.queue_free()
	for entry: Array in buttons:
		box.add_child(_make_button(entry[0], entry[1]))
	_end_title.text = title
	_end_body.text = body
	_end_body.visible = true
	_end_panel.visible = true


func _process(_delta: float) -> void:
	if _player == null:
		return
	var p := _player.physics
	_speed_label.text = "%d" % int(round(p.speed() * 3.6))
	var altitude := p.pos.y - _terrain.base_y(TerrainGen.LENGTH) + 60.0
	var remaining := maxf(0.0, TerrainGen.LENGTH - p.pos.z)
	var t := int(_time)
	_mount_btn.visible = (not _player.mounted) or _player.can_dismount()
	_mount_btn.text = "BİN" if not _player.mounted else "İN"
	_work_bar.visible = not _player.mounted and not _player.health.is_dead
	if _work_bar.visible:
		if _player.action != "":
			_work_progress.visible = true
			_work_progress.value = _player.action_ratio() * 100.0
			_rest_label.text = "Kar kazılıyor…" if _player.action == "dig" else "Odun kesiliyor…"
		else:
			_work_progress.visible = false
			match _player.rest_state():
				"fire":
					_rest_label.text = "Ateş başında: hızlı dinlenme"
				"pit":
					_rest_label.text = "Çukurda: orta dinlenme   ·   Ateş yakabilirsin"
				_:
					_rest_label.text = "Açıkta: az dinlenme   ·   Kar kaz"
	_info_label.text = "Rakım %d m   ·   Kalan %.2f km   ·   %02d:%02d" % [int(altitude), remaining / 1000.0, t / 60, t % 60]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_toggle_pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_toggle_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and _player != null and not _end_panel.visible:
		_set_paused(true)


func _toggle_pause() -> void:
	if _end_panel.visible or _player == null:
		return
	if market.visible or _settings_panel.visible:
		market.visible = false
		_settings_panel.visible = false
		_pause_panel.visible = true
		return
	_set_paused(not get_tree().paused)


func _set_paused(value: bool) -> void:
	get_tree().paused = value
	_pause_panel.visible = value
	touch.visible = not value and _player != null and _player.mounted
	if not value:
		market.visible = false
		_settings_panel.visible = false


func open_market() -> void:
	Sfx.play("click", -6.0)
	_pause_panel.visible = false
	market.open()


func _on_market_closed() -> void:
	if _end_panel.visible:
		return
	_pause_panel.visible = get_tree().paused


func _refresh_gold() -> void:
	_gold_label.text = "ALTIN  %d" % Profile.gold


func _on_health_changed(current: float, maximum: float) -> void:
	_health_bar.max_value = maximum
	_health_bar.value = current
	_health_label.text = "CAN  %d" % int(ceil(current))


func _on_energy_changed(current: float, maximum: float) -> void:
	_energy_bar.max_value = maximum
	_energy_bar.value = current
	_energy_label.text = "ENERJİ  %d" % int(ceil(current)) if current > 0.0 else "ENERJİ BİTTİ: ye ya da dinlen"


func _refresh_slots() -> void:
	for id: String in _slots:
		var b: Button = _slots[id]
		var n := _player.inventory.count(id)
		var verb := "Ateş yak" if (id == ItemDB.LIGHTER or id == ItemDB.WOOD) else ("Ye" if id == ItemDB.FOOD else "Kullan")
		b.text = "%s  x%d\n%s" % [ItemDB.ITEMS[id]["short"], n, verb]
		b.modulate.a = 1.0 if n > 0 else 0.5


func _show_toast(text: String) -> void:
	_toast.text = text
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)


func _on_damaged(amount: float, _source: String) -> void:
	_flash.color.a = clampf(amount / 40.0, 0.15, 0.5)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.5)


func _on_trick(trick_name: String) -> void:
	_show_trick(trick_name + "!", Color(1.0, 0.85, 0.3))


func _show_trick(text: String, color: Color) -> void:
	_trick_label.text = text
	_trick_label.modulate = color
	if _trick_tween:
		_trick_tween.kill()
	_trick_tween = create_tween()
	_trick_tween.tween_property(_trick_label, "modulate:a", 1.0, 0.1)
	_trick_tween.tween_interval(1.0)
	_trick_tween.tween_property(_trick_label, "modulate:a", 0.0, 0.4)


# ---------------------------------------------------------------- Kurulum

func _build() -> void:
	_flash = ColorRect.new()
	_flash.color = Color(0.9, 0.05, 0.05, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_flash)

	_game_root = Control.new()
	_game_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_root.visible = false
	add_child(_game_root)

	touch = TouchControls.new()
	touch.process_mode = Node.PROCESS_MODE_PAUSABLE
	_game_root.add_child(touch)

	# Can
	var hp_box := PanelContainer.new()
	hp_box.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.35), 12, 12))
	hp_box.position = Vector2(20, 18)
	_game_root.add_child(hp_box)
	var hp_v := VBoxContainer.new()
	hp_box.add_child(hp_v)
	_health_label = _label("CAN  100", 18)
	hp_v.add_child(_health_label)
	_health_bar = ProgressBar.new()
	_health_bar.custom_minimum_size = Vector2(250, 16)
	_health_bar.show_percentage = false
	_health_bar.add_theme_stylebox_override("background", _box(Color(1, 1, 1, 0.15), 6, 0))
	_health_bar.add_theme_stylebox_override("fill", _box(Color(0.9, 0.2, 0.2), 6, 0))
	hp_v.add_child(_health_bar)
	_energy_label = _label("ENERJİ  100", 18)
	hp_v.add_child(_energy_label)
	_energy_bar = ProgressBar.new()
	_energy_bar.custom_minimum_size = Vector2(250, 16)
	_energy_bar.show_percentage = false
	_energy_bar.add_theme_stylebox_override("background", _box(Color(1, 1, 1, 0.15), 6, 0))
	_energy_bar.add_theme_stylebox_override("fill", _box(Color(0.98, 0.75, 0.15), 6, 0))
	hp_v.add_child(_energy_bar)
	_gold_label = _label("ALTIN  0", 18)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
	hp_v.add_child(_gold_label)

	# Envanter: dokununca kullan
	var slots := HBoxContainer.new()
	slots.position = Vector2(20, 178)
	slots.add_theme_constant_override("separation", 8)
	_game_root.add_child(slots)
	for id: String in [ItemDB.FOOD, ItemDB.MEDKIT, ItemDB.LIGHTER, ItemDB.WOOD]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(96, 62)
		b.add_theme_font_size_override("font_size", 17)
		var col := ItemDB.color(id)
		b.add_theme_stylebox_override("normal", _box(Color(col.r * 0.45, col.g * 0.45, col.b * 0.45, 0.8), 10, 6))
		b.add_theme_stylebox_override("pressed", _box(Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, 0.9), 10, 6))
		b.add_theme_stylebox_override("hover", _box(Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, 0.85), 10, 6))
		b.focus_mode = Control.FOCUS_NONE
		var item_id := id
		b.pressed.connect(func() -> void: _player.use_item(item_id))
		slots.add_child(b)
		_slots[id] = b

	# İn / bin
	_mount_btn = Button.new()
	_mount_btn.text = "İN"
	_mount_btn.focus_mode = Control.FOCUS_NONE
	_mount_btn.add_theme_font_size_override("font_size", 26)
	_mount_btn.add_theme_stylebox_override("normal", _box(Color(0.1, 0.3, 0.5, 0.85), 12, 8))
	_mount_btn.add_theme_stylebox_override("pressed", _box(Color(0.15, 0.45, 0.7, 0.95), 12, 8))
	_mount_btn.add_theme_stylebox_override("hover", _box(Color(0.12, 0.35, 0.55, 0.9), 12, 8))
	_anchor_top_right(_mount_btn, Vector2(-170, 120), Vector2(-20, 190))
	_mount_btn.visible = false
	_mount_btn.pressed.connect(func() -> void: _player.toggle_mount())
	_game_root.add_child(_mount_btn)

	# Mola eylemleri: kaz, odun kes, ateş yak
	_work_bar = VBoxContainer.new()
	_work_bar.anchor_left = 0.5
	_work_bar.anchor_right = 0.5
	_work_bar.anchor_top = 1.0
	_work_bar.anchor_bottom = 1.0
	_work_bar.offset_left = -330
	_work_bar.offset_right = 330
	_work_bar.offset_top = -170
	_work_bar.offset_bottom = -20
	_work_bar.add_theme_constant_override("separation", 8)
	_work_bar.visible = false
	_game_root.add_child(_work_bar)
	_rest_label = _label("", 20)
	_rest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_work_bar.add_child(_rest_label)
	_work_progress = ProgressBar.new()
	_work_progress.custom_minimum_size = Vector2(0, 14)
	_work_progress.show_percentage = false
	_work_progress.add_theme_stylebox_override("background", _box(Color(1, 1, 1, 0.2), 6, 0))
	_work_progress.add_theme_stylebox_override("fill", _box(Color(0.5, 0.85, 1.0), 6, 0))
	_work_progress.visible = false
	_work_bar.add_child(_work_progress)
	var acts := HBoxContainer.new()
	acts.alignment = BoxContainer.ALIGNMENT_CENTER
	acts.add_theme_constant_override("separation", 14)
	_work_bar.add_child(acts)
	for entry: Array in [["KAZ", Color(0.3, 0.55, 0.8), func() -> void: _player.start_dig()],
			["ODUN KES", Color(0.55, 0.36, 0.2), func() -> void: _player.start_chop()],
			["ATEŞ YAK", Color(0.9, 0.4, 0.1), func() -> void: _player.try_light_fire()]]:
		var ab := Button.new()
		ab.text = entry[0]
		ab.custom_minimum_size = Vector2(200, 76)
		ab.focus_mode = Control.FOCUS_NONE
		ab.add_theme_font_size_override("font_size", 24)
		var c: Color = entry[1]
		ab.add_theme_stylebox_override("normal", _box(Color(c.r, c.g, c.b, 0.8), 14, 8))
		ab.add_theme_stylebox_override("hover", _box(Color(c.r, c.g, c.b, 0.9), 14, 8))
		ab.add_theme_stylebox_override("pressed", _box(Color(c.r * 1.2, c.g * 1.2, c.b * 1.2, 1.0), 14, 8))
		ab.pressed.connect(entry[2])
		acts.add_child(ab)

	# Kısa bildirimler
	_toast = _label("", 26)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_stylebox_override("normal", _box(Color(0.05, 0.08, 0.15, 0.8), 12, 12))
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 0.4
	_toast.anchor_bottom = 0.4
	_toast.modulate.a = 0.0
	_game_root.add_child(_toast)

	# Hız
	_speed_label = _label("0", 56)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_anchor_top_right(_speed_label, Vector2(-250, 6), Vector2(-90, 76))
	_game_root.add_child(_speed_label)
	var unit := _label("km/sa", 20)
	_anchor_top_right(unit, Vector2(-84, 36), Vector2(-16, 66))
	_game_root.add_child(unit)

	# Bilgi satırı
	_info_label = _label("", 18)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_anchor_top_right(_info_label, Vector2(-620, 76), Vector2(-16, 104))
	_game_root.add_child(_info_label)

	# Numara / olay bildirimi
	_trick_label = _label("", 44)
	_trick_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trick_label.anchor_left = 0.0
	_trick_label.anchor_right = 1.0
	_trick_label.anchor_top = 0.28
	_trick_label.anchor_bottom = 0.28
	_trick_label.modulate.a = 0.0
	_game_root.add_child(_trick_label)

	# Duraklat butonu
	var pause_btn := Button.new()
	pause_btn.text = "  II  "
	pause_btn.add_theme_font_size_override("font_size", 26)
	pause_btn.anchor_left = 0.5
	pause_btn.anchor_right = 0.5
	pause_btn.offset_left = -40
	pause_btn.offset_right = 40
	pause_btn.offset_top = 14
	pause_btn.offset_bottom = 70
	pause_btn.pressed.connect(_toggle_pause)
	_game_root.add_child(pause_btn)

	var pause_buttons: Array = [["Devam et", func() -> void: _set_paused(false)], ["Market", open_market],
		["Ayarlar", _open_settings], ["Yeniden başla", _restart]]
	_pause_panel = _panel("Duraklatıldı", "", pause_buttons)
	var levels_row := HBoxContainer.new()
	levels_row.add_theme_constant_override("separation", 10)
	for i in GameSession.LEVELS.size():
		var lb := Button.new()
		lb.text = "Bölüm %d" % (i + 1)
		lb.custom_minimum_size = Vector2(165, 52)
		lb.add_theme_font_size_override("font_size", 20)
		lb.pressed.connect(func() -> void: level_requested.emit(i))
		levels_row.add_child(lb)
	(_pause_panel.get_meta("box") as VBoxContainer).add_child(levels_row)
	_end_panel = _panel("", "", [])

	_settings_panel = _panel("Ayarlar", "", [["Ses: Açık", _toggle_sound], ["Geri", _close_settings]])
	for c in (_settings_panel.get_meta("box") as VBoxContainer).get_children():
		if c is Button:
			_sound_btn = c
			break
	_update_sound_btn()

	market = Market.new()
	add_child(market)
	market.closed.connect(_on_market_closed)
	_refresh_gold()
	_end_title = _end_panel.get_meta("title")
	_end_body = _end_panel.get_meta("body")

	# Yükleme ekranı
	_loading = ColorRect.new()
	(_loading as ColorRect).color = Color(0.07, 0.1, 0.17)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_loading)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(center)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 18)
	center.add_child(lv)
	var title := _label("KIZAK", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(title)
	_level_label = _label("", 30)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(_level_label)
	var sub := _label("Dağ oluşturuluyor…", 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(sub)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(420, 14)
	_loading_bar.show_percentage = false
	_loading_bar.add_theme_stylebox_override("background", _box(Color(1, 1, 1, 0.15), 6, 0))
	_loading_bar.add_theme_stylebox_override("fill", _box(Color(0.55, 0.8, 1.0), 6, 0))
	lv.add_child(_loading_bar)


func _open_settings() -> void:
	Sfx.play("click", -6.0)
	_pause_panel.visible = false
	_settings_panel.visible = true


func _close_settings() -> void:
	Sfx.play("click", -6.0)
	_settings_panel.visible = false
	_pause_panel.visible = true


func _toggle_sound() -> void:
	Profile.set_sound(not Profile.sound_on)
	Sfx.play("click", -6.0)
	_update_sound_btn()


func _update_sound_btn() -> void:
	_sound_btn.text = "Ses: Açık" if Profile.sound_on else "Ses: Kapalı"


func _restart() -> void:
	get_tree().paused = false
	restart_requested.emit()


func _panel(title: String, body: String, buttons: Array) -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.08, 0.11, 0.18, 0.95), 18, 32))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	panel.add_child(v)
	var t := _label(title, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var b := _label(body, 22)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.visible = body != ""
	v.add_child(b)
	for entry: Array in buttons:
		v.add_child(_make_button(entry[0], entry[1]))
	root.set_meta("box", v)
	root.set_meta("title", t)
	root.set_meta("body", b)
	return root


func _make_button(text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(340, 58)
	btn.add_theme_font_size_override("font_size", 22)
	btn.pressed.connect(action)
	return btn


func _label(text: String, fsize: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func _anchor_top_right(c: Control, off_tl: Vector2, off_br: Vector2) -> void:
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.anchor_top = 0.0
	c.anchor_bottom = 0.0
	c.offset_left = off_tl.x
	c.offset_top = off_tl.y
	c.offset_right = off_br.x
	c.offset_bottom = off_br.y


static func _box(c: Color, radius: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s
