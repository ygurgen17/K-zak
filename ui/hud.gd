class_name Hud
extends CanvasLayer
## Oyun arayüzü: can, hız, rakım/kalan mesafe, süre, numara bildirimleri,
## yükleme ekranı, duraklatma ve oyun sonu panelleri.

signal restart_requested
signal level_requested(index: int)
signal start_requested(index: int)
signal enter_cabin_requested
signal endless_requested
signal journey_requested(index: int, time_trial: bool)
signal settings_changed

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
var _needs_label: Label
var _xp_label: Label
var _buff_label: Label
var _land_label: Label
var _bag_label: Label
var _melt_btn: Button
var _tea_btn: Button
var _work_bar: Control
var _work_progress: ProgressBar
var _work_label: Label
var _rest_label: Label
var _settings_panel: Control
var _sound_btn: Button
var market: Market
var _temp_bar: ProgressBar
var _temp_label: Label
var _yeti_label: Label
var _cabin_btn: Button
var _menu: Control
var _menu_gold: Label
var _menu_levels: HBoxContainer
var _hint: Label
var _hint_tween: Tween
var _hints_btn: Button
var _vibrate_btn: Button
var _set_btns := {}
var _pause_levels: Array[Button] = []
var _market_paused_game := false
var _from_menu := false
var yeti: Yeti
var cabin_ui: CabinUI
var info_panel: InfoPanel
## Kulübe içindeyken oyun arayüzü gizli.
var inside := false
var day_night: DayNight
var avalanche: Avalanche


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
	EventBus.jump_rewarded.connect(func(gold: int, _h: float, info: String) -> void:
		_show_trick("+%d altın\n%s" % [gold, info], Color(1.0, 0.85, 0.3))
		Sfx.play("coin", -2.0))
	EventBus.animal_killed.connect(func(n: String, gold: int) -> void:
		_show_trick("+%d altın\n%s avlandı" % [gold, n], Color(1.0, 0.85, 0.3))
		Sfx.play("coin", -2.0))
	EventBus.hint.connect(_on_hint)
	EventBus.level_up.connect(func(l: int) -> void:
		_show_trick("SEVİYE %d!\n+%d altın" % [l, 20 * l], Color(0.5, 0.9, 1.0))
		_show_toast(Profile.level_summary())
		Sfx.play("buy", -1.0)
		Sfx.vibrate(120))
	EventBus.checkpoint_reached.connect(func(i: int) -> void: _show_toast("Kontrol noktası: Kulübe %d" % (i + 1)))


func bind(player: Player, terrain: TerrainGen) -> void:
	_player = player
	_terrain = terrain
	player.health.changed.connect(_on_health_changed)
	_on_health_changed(player.health.current, player.health.max_health)
	player.energy.changed.connect(_on_energy_changed)
	_on_energy_changed(player.energy.current, player.energy.max_energy)
	player.inventory.changed.connect(_refresh_slots)
	_refresh_slots()
	player.temperature.changed.connect(_on_temp_changed)
	_on_temp_changed(player.temperature.current, TemperatureComponent.MAX)
	player.mounted_changed.connect(func(m: bool) -> void: touch.walk_mode = not m)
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
	if _restore_armed > 0.0:
		_restore_armed -= _delta
		if _restore_armed <= 0.0:
			_update_sound_btn()
	if _player == null:
		return
	var p := _player.physics
	_speed_label.text = "%d" % int(round(p.speed() * 3.6))
	var altitude := p.pos.y - _terrain.base_y(TerrainGen.LENGTH) + 60.0
	var remaining := maxf(0.0, TerrainGen.LENGTH - p.pos.z)
	if GameSession.endless:
		remaining = -p.pos.z
	var t := int(_time)
	if _player.mounted:
		_mount_btn.visible = _player.can_dismount()
		_mount_btn.text = "İN"
		_mount_btn.disabled = false
	else:
		_mount_btn.visible = not _player.health.is_dead
		_mount_btn.disabled = not _player.can_mount()
		_mount_btn.text = "BİN" if _player.can_mount() else "Tahtaya yürü"
	_cabin_btn.visible = not _player.mounted and _player.rest_state() == "cabin"
	var heat := not _player.mounted and _player.near_heat()
	_melt_btn.visible = heat and Profile.owned.get("canteen", false)
	_tea_btn.visible = heat and Profile.owned.get("thermos", false)
	_buff_label.text = _player.buff_text()
	var airborne := _player.mounted and not p.grounded and p.air_time > 0.25
	_land_label.visible = airborne
	if airborne:
		var ok := p.landing_ok()
		_land_label.text = "İNİŞ HAZIR" if ok else "DÜZELT!"
		_land_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5) if ok else Color(1.0, 0.35, 0.3))
	var nd := _player.needs
	_needs_label.text = "AÇLIK %d  ·  SU %d  ·  UYKU %d%s" % [int(nd.hunger), int(nd.thirst), int(nd.sleep), ("\n" + NeedsComponent.injury_name(nd.injury)) if nd.injury != "" else ""]
	_needs_label.add_theme_color_override("font_color", Color(1, 0.5, 0.4) if (nd.hunger < 25 or nd.thirst < 25 or nd.sleep < 25 or nd.injury != "") else Color(0.85, 0.9, 1.0))
	if avalanche and avalanche.active:
		_yeti_label.visible = true
		_yeti_label.text = "ÇIĞ  %d m" % int(maxf(avalanche.distance, 0.0))
		_yeti_label.add_theme_color_override("font_color", Color(1, 0.3, 0.25) if avalanche.distance < 25.0 else Color(1, 1, 1))
	elif yeti and is_instance_valid(yeti) and yeti.active:
		_yeti_label.visible = true
		_yeti_label.text = "YETİ  %d m" % int(yeti.distance)
		_yeti_label.add_theme_color_override("font_color", Color(1, 0.3, 0.25) if yeti.distance < 30.0 else Color(1, 1, 1))
	else:
		_yeti_label.visible = false
	_work_bar.visible = not _player.mounted and not _player.health.is_dead
	if _work_bar.visible:
		if _player.action != "":
			_work_progress.visible = true
			_work_progress.value = _player.action_ratio() * 100.0
			_rest_label.text = {"dig": "Kar kazılıyor…", "chop": "Odun kesiliyor…", "melt": "Kar eritiliyor…", "tea": "Çay demleniyor…"}.get(_player.action, "")
		else:
			_work_progress.visible = false
			match _player.rest_state():
				"cabin":
					_rest_label.text = "Kulübede: güvenli, hızlı dinlenme ve ısınma"
				"cave":
					_rest_label.text = "Mağarada: rüzgârsız, güvenli, iyi dinlenme"
				"fire":
					_rest_label.text = "Ateş başında: hızlı dinlenme"
				"pit":
					_rest_label.text = "Çukurda: orta dinlenme   ·   Ateş yakabilirsin"
				_:
					_rest_label.text = "Açıkta: az dinlenme   ·   Kar kaz"
	var clock := ("Saat " + day_night.clock_text() + "   ·   ") if day_night else ""
	if GameSession.endless:
		_info_label.text = "%sMesafe %d m   ·   Rekor %d m   ·   %02d:%02d" % [clock, int(p.pos.z), int(Profile.best_distance), t / 60, t % 60]
	else:
		_info_label.text = "%sRakım %d m   ·   Kalan %.2f km   ·   %02d:%02d" % [clock, int(altitude), remaining / 1000.0, t / 60, t % 60]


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
	if _menu.visible or (inside and not market.visible):
		return
	if market.visible or _settings_panel.visible:
		market.visible = false
		_settings_panel.visible = false
		_on_market_closed()
		return
	_set_paused(not get_tree().paused)


func _set_paused(value: bool) -> void:
	get_tree().paused = value
	_pause_panel.visible = value
	touch.visible = not value
	if value:
		for i in _pause_levels.size():
			_pause_levels[i].disabled = i > Profile.unlocked
	if not value:
		market.visible = false
		_settings_panel.visible = false


func open_market() -> void:
	Sfx.play("click", -6.0)
	_pause_panel.visible = false
	_market_paused_game = false
	if _menu.visible:
		_menu.visible = false
		_from_menu = true
	elif not get_tree().paused and not _end_panel.visible and not _menu.visible:
		# Kulübeden açıldı: oyunu durdur, kapanınca devam et.
		get_tree().paused = true
		touch.visible = false
		_market_paused_game = true
	market.open()


func _on_market_closed() -> void:
	if _from_menu:
		_from_menu = false
		_menu.visible = true
		return
	if _end_panel.visible:
		return
	if _market_paused_game:
		_market_paused_game = false
		get_tree().paused = false
		touch.visible = not inside
		return
	_pause_panel.visible = get_tree().paused


func _refresh_gold() -> void:
	_gold_label.text = "ALTIN  %d" % Profile.gold
	if _menu_gold:
		_menu_gold.text = "Altın: %d     ·     Seviye %d     ·     En yüksek zıplama: %.1f m" % [Profile.gold, Profile.level, Profile.best_jump]
	if _xp_label:
		_xp_label.text = ("SEVİYE %d  ·  %d/%d XP" % [Profile.level, Profile.xp, Profile.xp_needed()]) if Profile.level < Profile.MAX_LEVEL else "SEVİYE %d  (MAKS)" % Profile.level


func _on_temp_changed(current: float, maximum: float) -> void:
	_temp_bar.max_value = maximum
	_temp_bar.value = current
	_temp_label.text = "SICAKLIK  %d" % int(ceil(current)) if current > 0.0 else "DONUYORSUN!"


func _on_hint(id: String, text: String) -> void:
	if not Profile.take_hint(id):
		return
	_hint.text = "İpucu: " + text
	if _hint_tween:
		_hint_tween.kill()
	_hint.modulate.a = 1.0
	_hint_tween = create_tween()
	_hint_tween.tween_interval(5.0)
	_hint_tween.tween_property(_hint, "modulate:a", 0.0, 0.6)


# ---------------------------------------------------------------- Ana menü

func show_menu() -> void:
	_refresh_gold()
	for c in _menu_levels.get_children():
		c.queue_free()
	for i in GameSession.LEVELS.size():
		var b := Button.new()
		var locked := i > Profile.unlocked
		b.text = ("Bölüm %d" % (i + 1)) + ("\n(kilitli)" if locked else "\n" + Progress.star_text(Profile.stars.get(str(i), 0)))
		b.custom_minimum_size = Vector2(148, 70)
		b.add_theme_font_size_override("font_size", 19)
		b.disabled = locked
		b.pressed.connect(func() -> void: _start(i))
		_menu_levels.add_child(b)
	var eb := Button.new()
	eb.text = "Sonsuz\n" + ("(kilitli)" if Profile.unlocked < 1 else "Rekor %d m" % int(Profile.best_distance))
	eb.custom_minimum_size = Vector2(148, 70)
	eb.add_theme_font_size_override("font_size", 20)
	eb.disabled = Profile.unlocked < 1
	eb.pressed.connect(func() -> void:
		_menu.visible = false
		endless_requested.emit())
	_menu_levels.add_child(eb)
	_game_root.visible = false
	_menu.visible = true


func _start(index: int) -> void:
	Sfx.play("click", -6.0)
	_menu.visible = false
	_game_root.visible = true
	touch.visible = true
	touch.walk_mode = false
	start_requested.emit(index)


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
		b.text = "%s\nx%d" % [ItemDB.ITEMS[id]["short"], n]
		b.modulate.a = 1.0 if n > 0 else 0.45
	_bag_label.text = "Çanta %.1f / %d kg" % [Profile.bag_weight(), int(Profile.bag_capacity())]
	_bag_label.add_theme_color_override("font_color", Color(1, 0.5, 0.4) if Profile.bag_weight() > Profile.bag_capacity() * 0.8 else Color(1, 1, 1))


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
	_temp_label = _label("SICAKLIK  100", 18)
	hp_v.add_child(_temp_label)
	_temp_bar = ProgressBar.new()
	_temp_bar.custom_minimum_size = Vector2(250, 16)
	_temp_bar.show_percentage = false
	_temp_bar.add_theme_stylebox_override("background", _box(Color(1, 1, 1, 0.15), 6, 0))
	_temp_bar.add_theme_stylebox_override("fill", _box(Color(0.45, 0.8, 1.0), 6, 0))
	hp_v.add_child(_temp_bar)
	_gold_label = _label("ALTIN  0", 18)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
	hp_v.add_child(_gold_label)
	_xp_label = _label("", 16)
	_xp_label.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
	hp_v.add_child(_xp_label)
	_needs_label = _label("", 16)
	hp_v.add_child(_needs_label)
	_buff_label = _label("", 24)
	_buff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buff_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_buff_label.offset_left = -300
	_buff_label.offset_right = 300
	_buff_label.offset_top = 84
	_buff_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.8))
	_game_root.add_child(_buff_label)
	_land_label = _label("", 30)
	_land_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_land_label.set_anchors_preset(Control.PRESET_CENTER)
	_land_label.offset_left = -200
	_land_label.offset_right = 200
	_land_label.offset_top = 70
	_land_label.offset_bottom = 115
	_game_root.add_child(_land_label)

	# Envanter: dokununca kullan
	var slots := HBoxContainer.new()
	slots.position = Vector2(20, 266)
	slots.add_theme_constant_override("separation", 8)
	_game_root.add_child(slots)
	_bag_label = _label("", 15)
	_bag_label.position = Vector2(22, 326)
	_game_root.add_child(_bag_label)
	for id: String in ItemDB.SLOTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(68, 56)
		b.add_theme_font_size_override("font_size", 15)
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
	_anchor_top_right(_mount_btn, Vector2(-230, 120), Vector2(-20, 190))
	_mount_btn.visible = false
	_mount_btn.pressed.connect(func() -> void: _player.toggle_mount())
	_mount_btn.add_theme_stylebox_override("disabled", _box(Color(0.2, 0.25, 0.3, 0.7), 12, 8))
	_game_root.add_child(_mount_btn)

	# Mola eylemleri: kaz, odun kes, ateş yak
	_work_bar = VBoxContainer.new()
	_work_bar.anchor_left = 0.5
	_work_bar.anchor_right = 0.5
	_work_bar.anchor_top = 1.0
	_work_bar.anchor_bottom = 1.0
	_work_bar.offset_left = -300
	_work_bar.offset_right = 470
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
			["ATEŞ YAK", Color(0.9, 0.4, 0.1), func() -> void: _player.try_light_fire()],
			["KAR ERİT", Color(0.3, 0.6, 0.95), func() -> void: _player.melt_snow()],
			["ÇAY", Color(0.7, 0.4, 0.15), func() -> void: _player.brew_tea()]]:
		var ab := Button.new()
		ab.text = entry[0]
		ab.custom_minimum_size = Vector2(130, 70)
		ab.focus_mode = Control.FOCUS_NONE
		ab.add_theme_font_size_override("font_size", 19)
		var c: Color = entry[1]
		ab.add_theme_stylebox_override("normal", _box(Color(c.r, c.g, c.b, 0.8), 14, 8))
		ab.add_theme_stylebox_override("hover", _box(Color(c.r, c.g, c.b, 0.9), 14, 8))
		ab.add_theme_stylebox_override("pressed", _box(Color(c.r * 1.2, c.g * 1.2, c.b * 1.2, 1.0), 14, 8))
		ab.pressed.connect(entry[2])
		acts.add_child(ab)
		if entry[0] == "KAR ERİT":
			_melt_btn = ab
		elif entry[0] == "ÇAY":
			_tea_btn = ab
	_cabin_btn = Button.new()
	_cabin_btn.text = "GİR"
	_cabin_btn.custom_minimum_size = Vector2(170, 76)
	_cabin_btn.focus_mode = Control.FOCUS_NONE
	_cabin_btn.add_theme_font_size_override("font_size", 24)
	_cabin_btn.add_theme_stylebox_override("normal", _box(Color(0.75, 0.6, 0.1, 0.85), 14, 8))
	_cabin_btn.add_theme_stylebox_override("hover", _box(Color(0.8, 0.65, 0.12, 0.9), 14, 8))
	_cabin_btn.add_theme_stylebox_override("pressed", _box(Color(0.95, 0.8, 0.2, 1.0), 14, 8))
	_cabin_btn.pressed.connect(func() -> void: enter_cabin_requested.emit())
	_cabin_btn.visible = false
	acts.add_child(_cabin_btn)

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

	# İpucu kutusu
	_hint = _label("", 22)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_stylebox_override("normal", _box(Color(0.1, 0.3, 0.55, 0.88), 12, 12))
	_hint.anchor_left = 0.5
	_hint.anchor_right = 0.5
	_hint.offset_left = -300
	_hint.offset_right = 300
	_hint.offset_top = 118
	_hint.modulate.a = 0.0
	_game_root.add_child(_hint)

	# Yeti mesafesi
	_yeti_label = _label("", 34)
	_yeti_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_anchor_top_right(_yeti_label, Vector2(-420, 200), Vector2(-20, 245))
	_yeti_label.visible = false
	_game_root.add_child(_yeti_label)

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
		["Ayarlar", _open_settings], ["Yetenekler", func() -> void:
			_info_from_pause = true
			open_skills()], ["Yeniden başla", _restart]]
	_pause_panel = _panel("Duraklatıldı", "", pause_buttons)
	var levels_row := HBoxContainer.new()
	levels_row.add_theme_constant_override("separation", 10)
	for i in GameSession.LEVELS.size():
		var lb := Button.new()
		lb.text = "B%d" % (i + 1)
		lb.custom_minimum_size = Vector2(80, 52)
		lb.add_theme_font_size_override("font_size", 20)
		lb.pressed.connect(func() -> void: level_requested.emit(i))
		levels_row.add_child(lb)
		_pause_levels.append(lb)
	(_pause_panel.get_meta("box") as VBoxContainer).add_child(levels_row)
	_end_panel = _panel("", "", [])

	_settings_panel = _panel("Ayarlar", "", [])
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	(_settings_panel.get_meta("box") as VBoxContainer).add_child(grid)
	for entry: Array in [["sound", _toggle_sound], ["music", func() -> void: _setting("music")],
			["vibrate", _toggle_vibrate], ["hints", _toggle_hints],
			["tilt", func() -> void: _setting("tilt")], ["invert", func() -> void: _setting("invert")],
			["size", func() -> void: _setting("size")], ["hand", func() -> void: _setting("hand")],
			["gfx", func() -> void: _setting("gfx")], ["hard", func() -> void: _setting("hard")], ["help", _open_help], ["backup", _backup], ["restore", _restore],
			["back", _close_settings]]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(290, 54)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(entry[1])
		grid.add_child(b)
		_set_btns[entry[0]] = b
	_sound_btn = _set_btns["sound"]
	_vibrate_btn = _set_btns["vibrate"]
	_hints_btn = _set_btns["hints"]
	_update_sound_btn()

	_build_menu()

	info_panel = InfoPanel.new()
	add_child(info_panel)
	info_panel.closed.connect(func() -> void:
		if _info_from_pause:
			_info_from_pause = false
			_pause_panel.visible = true
		else:
			_menu.visible = true)

	cabin_ui = CabinUI.new()
	add_child(cabin_ui)
	cabin_ui.market_requested.connect(open_market)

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
	if _menu.visible:
		_menu.visible = false
		_from_menu = true
	_settings_panel.visible = true


func _close_settings() -> void:
	Sfx.play("click", -6.0)
	_settings_panel.visible = false
	if _from_menu:
		_from_menu = false
		_menu.visible = true
	else:
		_pause_panel.visible = true


func _toggle_hints() -> void:
	Profile.set_hints(not Profile.hints_on)
	Sfx.play("click", -6.0)
	_update_sound_btn()


var _info_from_pause := false


func _open_help() -> void:
	Sfx.play("click", -6.0)
	_settings_panel.visible = false
	if not _from_menu:
		_info_from_pause = true
	_from_menu = false
	info_panel.open("Nasıl oynanır", func(p: InfoPanel) -> void:
		p.row("Sürüş", "Sol yarıda sürükle: dön. GAZ hızlandırır (enerji harcar), FREN yavaşlatır. Yokuşta gaz ver.")
		p.row("Zıplama ve hareketler", "ZIPLA ya da rampa. Havada çubuk sağ-sol: dönüş, yukarı-aşağı: takla. Bırakınca iniş açısına gelirsin. 'İNİŞ HAZIR' yeşilken in.")
		p.row("Kombo", "Aynı zıplamada dönüş + takla + grab: KOMBO. 5 sn içinde art arda hareket: ZİNCİR çarpanı.")
		p.row("Hayatta kalma", "Enerji, sıcaklık, açlık, susuzluk, uyku. Dur, in: KAZ (çukur) → ODUN → ATEŞ YAK. Kulübeler güvenli.")
		p.row("Hayvanlar", "VUR ile saldır. Kurt ve domuz kovalar, ayı güçlüdür. Gece avı +%50 altın. Boss'lar: Kurt Lideri, Dev Ayı.")
		p.row("İlerleme", "Seviye atla, Yetenekler'den puan harca. Yoldaki parlayan güçlendirmeleri topla. Yolculuk modunu dene.")
		p.row("Yedek", "Ayarlar → Yedek kodunu kopyala. Telefon değişince 'Yedekten yükle' ile geri al."))


func open_skills() -> void:
	Sfx.play("click", -6.0)
	_menu.visible = false
	_pause_panel.visible = false
	info_panel.open("Yetenekler", func(p: InfoPanel) -> void:
		p.row("Seviye %d  ·  Harcanabilir puan: %d" % [Profile.level, Profile.skill_points()], "Her seviye atlayışta 1 puan. Dal başına en fazla %d." % Profile.SKILL_MAX)
		for id: String in Profile.SKILLS:
			var sk: Dictionary = Profile.SKILLS[id]
			var r := Profile.skill(id)
			var bar := "●".repeat(r) + "○".repeat(Profile.SKILL_MAX - r)
			var sid := id
			p.row("%s   %s" % [sk["name"], bar], sk["desc"], "+1" if r < Profile.SKILL_MAX else "Tamam",
				Profile.skill_points() > 0 and r < Profile.SKILL_MAX, func() -> void:
					if Profile.add_skill(sid):
						Sfx.play("buy", -4.0))
		p.row("Puanları sıfırla", "Tüm puanlar geri gelir.", "%d altın" % Profile.SKILL_RESET_PRICE, Profile.gold >= Profile.SKILL_RESET_PRICE, func() -> void:
			Profile.reset_skills()))


func _open_journey() -> void:
	Sfx.play("click", -6.0)
	_menu.visible = false
	info_panel.open("Yolculuk: Zirveden köye", func(p: InfoPanel) -> void:
		p.row("Uzun rota, 3 bölüm", "Düz koridor yol, dönemeçler, yokuşlar, devrik ağaçlar. Süreye karşı: sadece yol ve madalyalar. Hayatta kalma: hayvanlar, soğuk, açlık.")
		for i in GameSession.JOURNEY.size():
			var j: Dictionary = GameSession.JOURNEY[i]
			var open: bool = i == 0 or Profile.journey_done.get(str(i - 1), false)
			var bt: float = Profile.journey_best.get("j%dt" % i, 0.0)
			var bs: float = Profile.journey_best.get("j%ds" % i, 0.0)
			var medal := ""
			if bt > 0.0:
				medal = "  ·  " + ["", "Bronz", "Gümüş", "Altın"][Main.journey_medal(bt, j["medals"])]
			var idx := i
			p.row(j["name"] + ("" if open else "  (kilitli)"), "Süre rekoru: %s%s" % [_fmt_time(bt), medal], "Süreye karşı", open,
				func() -> void:
					info_panel.visible = false
					journey_requested.emit(idx, true))
			p.row("", "Hayatta kalma rekoru: %s" % _fmt_time(bs), "Hayatta kalma", open,
				func() -> void:
					info_panel.visible = false
					journey_requested.emit(idx, false)))


static func _fmt_time(t: float) -> String:
	if t <= 0.0:
		return "—"
	return "%02d:%02d" % [int(t) / 60, int(t) % 60]


func _open_daily() -> void:
	Sfx.play("click", -6.0)
	_menu.visible = false
	info_panel.open("Günlük görevler", func(p: InfoPanel) -> void:
		var tasks: Array = Profile.daily.get("tasks", [])
		for i in tasks.size():
			var t: Dictionary = tasks[i]
			var done: bool = t["progress"] >= t["need"]
			var sub := "İlerleme: %d / %d   ·   Ödül: %d altın" % [int(minf(t["progress"], t["need"])), int(t["need"]), t["reward"]]
			var btn := "Alındı" if t["claimed"] else ("Ödülü al" if done else "Devam ediyor")
			var idx := i
			p.row(t["text"], sub, btn, done and not t["claimed"], func() -> void: Progress.claim_daily(idx))
		p.row("Yeni görevler yarın", "Her gün 3 yeni görev gelir."))


func _open_achievements() -> void:
	Sfx.play("click", -6.0)
	_menu.visible = false
	info_panel.open("Başarımlar", func(p: InfoPanel) -> void:
		var got := 0
		for id: String in Progress.ACHIEVEMENTS:
			if Profile.achievements.get(id, false):
				got += 1
		p.row("%d / %d başarım" % [got, Progress.ACHIEVEMENTS.size()], "Kurt avlanan: %d   ·   Yakılan ateş: %d   ·   Rekor zıplama: %.1f m" % [
			Profile.stats.get("wolves", 0), Profile.stats.get("fires", 0), Profile.best_jump])
		for id: String in Progress.ACHIEVEMENTS:
			var a: Dictionary = Progress.ACHIEVEMENTS[id]
			var ok: bool = Profile.achievements.get(id, false)
			p.row(("✓ " if ok else "") + a["name"], "%s   ·   %d altın" % [a["desc"], a["gold"]]))


func _build_menu() -> void:
	_menu = Control.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.visible = false
	add_child(_menu)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.06, 0.12, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	center.add_child(v)
	var title := _label("KIZAK", 84)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := _label("Dağda hayatta kal", 24)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	_menu_gold = _label("", 22)
	_menu_gold.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
	_menu_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_menu_gold)
	_menu_levels = HBoxContainer.new()
	_menu_levels.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu_levels.add_theme_constant_override("separation", 12)
	v.add_child(_menu_levels)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var mb := _make_button("Market", open_market)
	mb.custom_minimum_size = Vector2(260, 58)
	row.add_child(mb)
	var sb := _make_button("Ayarlar", _open_settings)
	sb.custom_minimum_size = Vector2(260, 58)
	row.add_child(sb)
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 12)
	v.add_child(row2)
	var jb := _make_button("YOLCULUK", _open_journey)
	jb.custom_minimum_size = Vector2(260, 58)
	var skb := _make_button("Yetenekler", open_skills)
	skb.custom_minimum_size = Vector2(260, 58)
	skb.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
	jb.add_theme_color_override("font_color", Color(0.6, 1.0, 0.75))
	var row0 := HBoxContainer.new()
	row0.alignment = BoxContainer.ALIGNMENT_CENTER
	row0.add_theme_constant_override("separation", 12)
	row0.add_child(jb)
	row0.add_child(skb)
	v.add_child(row0)
	v.move_child(row0, row.get_index())
	var db := _make_button("Günlük görevler", _open_daily)
	db.custom_minimum_size = Vector2(260, 58)
	row2.add_child(db)
	var ab := _make_button("Başarımlar", _open_achievements)
	ab.custom_minimum_size = Vector2(260, 58)
	row2.add_child(ab)


func _toggle_sound() -> void:
	Profile.set_sound(not Profile.sound_on)
	Sfx.play("click", -6.0)
	_update_sound_btn()


func _update_sound_btn() -> void:
	_sound_btn.text = "Ses: Açık" if Profile.sound_on else "Ses: Kapalı"
	_hints_btn.text = "İpuçları: Açık" if Profile.hints_on else "İpuçları: Kapalı"
	_vibrate_btn.text = "Titreşim: Açık" if Profile.vibrate_on else "Titreşim: Kapalı"
	(_set_btns["music"] as Button).text = "Müzik: Açık" if Profile.music_on else "Müzik: Kapalı"
	(_set_btns["tilt"] as Button).text = "Kontrol: Eğme" if Profile.tilt else "Kontrol: Dokunmatik"
	(_set_btns["invert"] as Button).text = "Eğme yönü: Ters" if Profile.tilt_invert else "Eğme yönü: Normal"
	(_set_btns["size"] as Button).text = "Butonlar: " + ["Küçük", "Normal", "Büyük"][Profile.button_size]
	(_set_btns["hand"] as Button).text = "Düzen: Sol el" if Profile.left_handed else "Düzen: Sağ el"
	(_set_btns["gfx"] as Button).text = "Grafik: " + ["Düşük", "Orta", "Yüksek"][Profile.graphics]
	(_set_btns["back"] as Button).text = "Geri"
	(_set_btns["backup"] as Button).text = "Yedek kodunu kopyala"
	(_set_btns["hard"] as Button).text = "Zor mod: Açık (x2 altın)" if Profile.hard else "Zor mod: Kapalı"
	(_set_btns["help"] as Button).text = "Nasıl oynanır"
	(_set_btns["restore"] as Button).text = "Yedekten yükle: tekrar bas!" if _restore_armed > 0.0 else "Yedekten yükle (panodan)"


var _restore_armed := 0.0
signal restored


## İlerlemeyi koda çevirip panoya kopyalar.
func _backup() -> void:
	Profile.save_now()
	DisplayServer.clipboard_set(Profile.export_code())
	Sfx.play("click", -6.0)
	EventBus.message.emit("Yedek kodu kopyalandı. Not defterine veya kendine mesaj olarak kaydet.")


## Panodaki kodu yükler (yanlışlıkla basılmasın diye iki kez basılır).
func _restore() -> void:
	Sfx.play("click", -6.0)
	var code := DisplayServer.clipboard_get()
	if not code.strip_edges().begins_with(Profile.CODE_PREFIX):
		EventBus.message.emit("Panoda yedek kodu yok. Önce kodu kopyala.")
		return
	if _restore_armed <= 0.0:
		_restore_armed = 3.0
		_update_sound_btn()
		EventBus.message.emit("Mevcut ilerlemenin yerine yedek yüklenecek. Onaylamak için tekrar bas.")
		return
	_restore_armed = 0.0
	if Profile.import_code(code):
		EventBus.message.emit("Yedek yüklendi")
		restored.emit()
	else:
		EventBus.message.emit("Kod bozuk, yüklenemedi")
	_update_sound_btn()


func _setting(id: String) -> void:
	match id:
		"music":
			Profile.set_music(not Profile.music_on)
		"tilt":
			Profile.tilt = not Profile.tilt
		"invert":
			Profile.tilt_invert = not Profile.tilt_invert
		"size":
			Profile.button_size = (Profile.button_size + 1) % 3
		"hand":
			Profile.left_handed = not Profile.left_handed
		"gfx":
			Profile.graphics = (Profile.graphics + 1) % 3
		"hard":
			Profile.hard = not Profile.hard
			EventBus.message.emit("Zor mod bir sonraki bölümde etkin" if Profile.hard else "Zor mod kapandı")
	Profile.mark_changed()
	Sfx.play("click", -6.0)
	_update_sound_btn()
	touch.queue_redraw()
	settings_changed.emit()


func _toggle_vibrate() -> void:
	Profile.set_vibrate(not Profile.vibrate_on)
	Sfx.play("click", -6.0)
	Sfx.vibrate(120)
	_update_sound_btn()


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
