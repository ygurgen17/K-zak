class_name Hud
extends CanvasLayer
## Oyun arayüzü: can, hız, rakım/kalan mesafe, süre, numara bildirimleri,
## yükleme ekranı, duraklatma ve oyun sonu panelleri.

signal restart_requested

var touch: TouchControls

var _player: Player
var _terrain: TerrainGen
var _time := 0.0

var _game_root: Control
var _health_bar: ProgressBar
var _health_label: Label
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


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	EventBus.trick_landed.connect(_on_trick)
	EventBus.player_damaged.connect(_on_damaged)
	EventBus.player_crashed.connect(func(_s: String) -> void: _show_trick("Düştün!", Color(1.0, 0.55, 0.45)))


func bind(player: Player, terrain: TerrainGen) -> void:
	_player = player
	_terrain = terrain
	player.health.changed.connect(_on_health_changed)
	_on_health_changed(player.health.current, player.health.max_health)
	_game_root.visible = true


func set_time(t: float) -> void:
	_time = t


func set_loading(progress: float) -> void:
	_loading_bar.value = progress * 100.0


func hide_loading() -> void:
	_loading.visible = false


func show_end(title: String, body: String) -> void:
	touch.visible = false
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
	_set_paused(not get_tree().paused)


func _set_paused(value: bool) -> void:
	get_tree().paused = value
	_pause_panel.visible = value
	touch.visible = not value


func _on_health_changed(current: float, maximum: float) -> void:
	_health_bar.max_value = maximum
	_health_bar.value = current
	_health_label.text = "CAN  %d" % int(ceil(current))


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

	_pause_panel = _panel("Duraklatıldı", "", [["Devam et", func() -> void: _set_paused(false)], ["Yeniden başla", _restart]])
	_end_panel = _panel("", "", [["Tekrar oyna", _restart]])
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
	var sub := _label("Dağ oluşturuluyor…", 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(sub)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(420, 14)
	_loading_bar.show_percentage = false
	_loading_bar.add_theme_stylebox_override("background", _box(Color(1, 1, 1, 0.15), 6, 0))
	_loading_bar.add_theme_stylebox_override("fill", _box(Color(0.55, 0.8, 1.0), 6, 0))
	lv.add_child(_loading_bar)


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
		var btn := Button.new()
		btn.text = entry[0]
		btn.custom_minimum_size = Vector2(300, 64)
		btn.add_theme_font_size_override("font_size", 24)
		btn.pressed.connect(entry[1])
		v.add_child(btn)
	root.set_meta("title", t)
	root.set_meta("body", b)
	return root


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
