class_name TouchControls
extends Control
## Çoklu dokunmatik kontrol:
## - Sol yarı: yatay sürükleme ile dönüş (sanal çubuk, dokunulan yerde açılır)
## - Sağ alt: ZIPLA ve FREN butonları
## Her parmak ayrı takip edilir; aynı anda dönüp zıplanabilir.

const STICK_RADIUS := 110.0
const DEADZONE := 0.08

var _stick_index := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _jump_index := -1
var _brake_index := -1
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	resized.connect(queue_redraw)
	queue_redraw.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_VISIBILITY_CHANGED:
		release_all()


func release_all() -> void:
	_stick_index = -1
	_jump_index = -1
	_brake_index = -1
	for a in ["steer_left", "steer_right", "jump", "brake"]:
		Input.action_release(a)
	queue_redraw()


func _jump_center() -> Vector2:
	return Vector2(size.x - 140.0, size.y - 150.0)


func _brake_center() -> Vector2:
	return Vector2(size.x - 330.0, size.y - 110.0)


func _stick_rest() -> Vector2:
	return Vector2(190.0, size.y - 170.0)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_on_press(t.index, t.position)
		else:
			_on_release(t.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_index:
			_stick_pos = d.position
			_apply_stick()
			queue_redraw()


func _on_press(index: int, p: Vector2) -> void:
	if p.y < size.y * 0.16:
		return  # Üst bant: duraklat butonu vb.
	if _jump_index == -1 and p.distance_to(_jump_center()) < 105.0:
		_jump_index = index
		Input.action_press("jump")
	elif _brake_index == -1 and p.distance_to(_brake_center()) < 85.0:
		_brake_index = index
		Input.action_press("brake")
	elif _stick_index == -1 and p.x < size.x * 0.5:
		_stick_index = index
		_stick_origin = p
		_stick_pos = p
		_apply_stick()


func _on_release(index: int) -> void:
	if index == _jump_index:
		_jump_index = -1
		Input.action_release("jump")
	elif index == _brake_index:
		_brake_index = -1
		Input.action_release("brake")
	elif index == _stick_index:
		_stick_index = -1
		Input.action_release("steer_left")
		Input.action_release("steer_right")


func _apply_stick() -> void:
	var dx := clampf((_stick_pos.x - _stick_origin.x) / STICK_RADIUS, -1.0, 1.0)
	if dx > DEADZONE:
		Input.action_press("steer_right", dx)
		Input.action_release("steer_left")
	elif dx < -DEADZONE:
		Input.action_press("steer_left", -dx)
		Input.action_release("steer_right")
	else:
		Input.action_release("steer_left")
		Input.action_release("steer_right")


func _draw() -> void:
	var base := _stick_origin if _stick_index != -1 else _stick_rest()
	draw_circle(base, STICK_RADIUS, Color(0.05, 0.1, 0.2, 0.22))
	draw_arc(base, STICK_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.7), 3.0, true)
	var knob := base
	if _stick_index != -1:
		knob.x = base.x + clampf(_stick_pos.x - base.x, -STICK_RADIUS, STICK_RADIUS)
	draw_circle(knob, 42.0, Color(0.05, 0.1, 0.2, 0.45))
	draw_arc(knob, 42.0, 0.0, TAU, 32, Color(1, 1, 1, 0.85), 3.0, true)
	_draw_label(base + Vector2(0, STICK_RADIUS + 26), "◀  YÖN  ▶", 20)

	var jc := _jump_center()
	draw_circle(jc, 90.0, Color(0.1, 0.4, 0.85, 0.75 if _jump_index != -1 else 0.45))
	draw_arc(jc, 90.0, 0.0, TAU, 48, Color(1, 1, 1, 0.8), 3.0, true)
	_draw_label(jc, "ZIPLA", 28)

	var bc := _brake_center()
	draw_circle(bc, 70.0, Color(0.85, 0.2, 0.12, 0.75 if _brake_index != -1 else 0.45))
	draw_arc(bc, 70.0, 0.0, TAU, 48, Color(1, 1, 1, 0.8), 3.0, true)
	_draw_label(bc, "FREN", 24)


func _draw_label(center: Vector2, text: String, fsize: int) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var at := center + Vector2(-w * 0.5, fsize * 0.35)
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 6, Color(0, 0, 0, 0.5))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(1, 1, 1, 0.95))
