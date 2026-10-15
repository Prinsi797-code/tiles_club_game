extends Control
# Small pill-shaped on/off switch (green when on, grey when off) drawn in
# code, so it needs no art and stays crisp at any size / on any device.
# Tap anywhere on it to flip. Emits `toggled(is_on)` only when the user
# (or set_on(..., true)) changes the value.

signal toggled(is_on: bool)

const COL_ON := Color("2FBF4B")
const COL_ON_BORDER := Color("1B8A33")
const COL_OFF := Color("C9BFAE")
const COL_OFF_BORDER := Color("A89C88")

var is_on: bool = true
var _t: float = 1.0   # 0 = knob left (off) ... 1 = knob right (on)


func _init(initial_on: bool = true):
	is_on = initial_on
	_t = 1.0 if initial_on else 0.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func set_on(value: bool, emit := false) -> void:
	if value == is_on:
		return
	is_on = value
	var tw = create_tween()
	tw.tween_method(_set_t, _t, 1.0 if is_on else 0.0, 0.14)
	if emit:
		toggled.emit(is_on)


func _set_t(v: float) -> void:
	_t = v
	queue_redraw()


# Finger-friendly hit area: the tappable zone is a bit bigger than the
# drawn switch.
const HIT_PAD := 14.0

func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2(-HIT_PAD, -HIT_PAD), size + Vector2(HIT_PAD, HIT_PAD) * 2.0).has_point(point)


# On a phone ONE tap arrives twice: as a screen touch AND as an emulated
# mouse click. Handling both flipped the switch on and straight back off,
# so it looked dead. Only one flip per frame is allowed now.
var _last_flip_frame := -1

func _gui_input(event: InputEvent) -> void:
	var tapped := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tapped = true
	elif event is InputEventScreenTouch and event.pressed:
		tapped = true
	if not tapped:
		return
	accept_event()
	var f := Engine.get_process_frames()
	if f - _last_flip_frame <= 2:
		return
	_last_flip_frame = f
	set_on(not is_on, true)


func _draw() -> void:
	var w = size.x
	var h = size.y
	var track = StyleBoxFlat.new()
	track.bg_color = COL_OFF.lerp(COL_ON, _t)
	track.border_color = COL_OFF_BORDER.lerp(COL_ON_BORDER, _t)
	var bw = max(2, int(h * 0.07))
	track.set_border_width_all(bw)
	track.set_corner_radius_all(int(h / 2.0))
	track.anti_aliasing = true
	draw_style_box(track, Rect2(Vector2.ZERO, size))

	var pad = h * 0.12
	var r = h / 2.0 - pad
	var cx = lerp(h / 2.0, w - h / 2.0, _t)
	draw_circle(Vector2(cx, h / 2.0 + 1.5), r, Color(0, 0, 0, 0.18))   # soft shadow
	draw_circle(Vector2(cx, h / 2.0), r, Color.WHITE)
