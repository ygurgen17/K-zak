class_name TouchControls
extends Control
## Çoklu dokunmatik kontrol:
## - Sol yarı: sanal çubuk (dokunulan yerde açılır). Kayarken yatay = dönüş,
##   inmişken iki eksen = yürüme.
## - Sağ alt: GAZ, FREN, ZIPLA, VUR (inmişken yalnızca VUR).
## Her parmak ayrı takip edilir.

const STICK_RADIUS := 110.0
const DEADZONE := 0.08
const GAS_R := 85.0
const BRAKE_R := 68.0
const JUMP_R := 66.0
const HIT_R := 60.0

## Yürüme vektörü (x: sağ, y: ileri). Oyuncu inmişken okur.
static var walk_vec := Vector2.ZERO
## Kayarken çubuğun dikey ekseni (+1 yukarı = öne takla, -1 aşağı = geriye).
static var stick_y := 0.0

## true: inmiş (yürüme modu).
var walk_mode := false:
	set(v):
		walk_mode = v
		release_all()

var _stick_index := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _jump_index := -1
var _brake_index := -1
var _gas_index := -1
var _hit_index := -1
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
	_gas_index = -1
	_hit_index = -1
	walk_vec = Vector2.ZERO
	stick_y = 0.0
	for a in ["steer_left", "steer_right", "jump", "brake", "accelerate", "attack"]:
		Input.action_release(a)
	queue_redraw()


func _gas_center() -> Vector2:
	return Vector2(size.x - 125.0, size.y - 125.0)


func _brake_center() -> Vector2:
	return Vector2(size.x - 305.0, size.y - 95.0)


func _jump_center() -> Vector2:
	return Vector2(size.x - 245.0, size.y - 270.0)


func _hit_center() -> Vector2:
	return Vector2(size.x - 95.0, size.y - 300.0) if not walk_mode else Vector2(size.x - 130.0, size.y - 130.0)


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
	if _hit_index == -1 and p.distance_to(_hit_center()) < HIT_R + 12.0:
		_hit_index = index
		Input.action_press("attack")
	elif not walk_mode and _gas_index == -1 and p.distance_to(_gas_center()) < GAS_R + 15.0:
		_gas_index = index
		Input.action_press("accelerate")
	elif not walk_mode and _brake_index == -1 and p.distance_to(_brake_center()) < BRAKE_R + 15.0:
		_brake_index = index
		Input.action_press("brake")
	elif not walk_mode and _jump_index == -1 and p.distance_to(_jump_center()) < JUMP_R + 15.0:
		_jump_index = index
		Input.action_press("jump")
	elif _stick_index == -1 and p.x < size.x * (0.24 if walk_mode else 0.5) and p.y > size.y * 0.35:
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
	elif index == _gas_index:
		_gas_index = -1
		Input.action_release("accelerate")
	elif index == _hit_index:
		_hit_index = -1
		Input.action_release("attack")
	elif index == _stick_index:
		_stick_index = -1
		walk_vec = Vector2.ZERO
		stick_y = 0.0
		Input.action_release("steer_left")
		Input.action_release("steer_right")


func _apply_stick() -> void:
	var off := (_stick_pos - _stick_origin) / STICK_RADIUS
	if walk_mode:
		var v := Vector2(off.x, -off.y).limit_length(1.0)
		walk_vec = v if v.length() > DEADZONE else Vector2.ZERO
		return
	var dy := clampf(-off.y, -1.0, 1.0)
	stick_y = dy if absf(dy) > 0.25 else 0.0
	var dx := clampf(off.x, -1.0, 1.0)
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
		var off := (_stick_pos - base).limit_length(STICK_RADIUS)
		knob = base + off
	draw_circle(knob, 42.0, Color(0.05, 0.1, 0.2, 0.45))
	draw_arc(knob, 42.0, 0.0, TAU, 32, Color(1, 1, 1, 0.85), 3.0, true)
	_draw_label(base + Vector2(0, STICK_RADIUS + 26), "YÜRÜ" if walk_mode else "◀ YÖN ▶   ▲▼ havada takla", 20)

	if not walk_mode:
		_draw_button(_gas_center(), GAS_R, Color(0.15, 0.65, 0.3), _gas_index != -1, "GAZ", 30)
		_draw_button(_brake_center(), BRAKE_R, Color(0.85, 0.2, 0.12), _brake_index != -1, "FREN", 24)
		_draw_button(_jump_center(), JUMP_R, Color(0.1, 0.4, 0.85), _jump_index != -1, "ZIPLA", 22)
	_draw_button(_hit_center(), HIT_R, Color(0.55, 0.15, 0.6), _hit_index != -1, "VUR", 24)


func _draw_button(c: Vector2, r: float, col: Color, pressed: bool, text: String, fsize: int) -> void:
	draw_circle(c, r, Color(col.r, col.g, col.b, 0.8 if pressed else 0.5))
	draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.8), 3.0, true)
	_draw_label(c, text, fsize)


func _draw_label(center: Vector2, text: String, fsize: int) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var at := center + Vector2(-w * 0.5, fsize * 0.35)
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 6, Color(0, 0, 0, 0.5))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(1, 1, 1, 0.95))
