class_name InfoPanel
extends Control
## Kaydırılabilir liste paneli (günlük görevler, başarımlar).

signal closed

var _title: Label
var _list: VBoxContainer
var _fill: Callable


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Hud._box(Color(0.08, 0.11, 0.18, 0.97), 18, 20))
	panel.anchor_left = 0.12
	panel.anchor_right = 0.88
	panel.anchor_top = 0.06
	panel.anchor_bottom = 0.94
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var header := HBoxContainer.new()
	v.add_child(header)
	_title = Market._text("", 32)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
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


## fill(panel) satırları row() ile ekler.
func open(title: String, fill: Callable) -> void:
	_title.text = title
	_fill = fill
	visible = true
	refresh()


func refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	_fill.call(self)


func row(title: String, sub: String, btn_text := "", enabled := false, action := Callable()) -> void:
	var r := PanelContainer.new()
	r.add_theme_stylebox_override("panel", Hud._box(Color(1, 1, 1, 0.06), 10, 10))
	_list.add_child(r)
	var h := HBoxContainer.new()
	r.add_child(h)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(info)
	info.add_child(Market._text(title, 21))
	info.add_child(Market._text(sub, 16, Color(0.75, 0.8, 0.88)))
	if btn_text != "":
		var b := Button.new()
		b.text = btn_text
		b.custom_minimum_size = Vector2(180, 50)
		b.add_theme_font_size_override("font_size", 19)
		b.disabled = not enabled
		if action.is_valid():
			b.pressed.connect(func() -> void:
				action.call()
				refresh())
		h.add_child(b)
