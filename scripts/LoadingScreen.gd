extends Control

const NEXT_SCENE := "res://scenes/PlayScreen.tscn"
const LOAD_SECONDS := 3.0   # how long the bar takes to fill (bigger = slower)
const BAR_W_FRAC := 0.84    # bar width as a fraction of the screen width
const BAR_H := 40.0
const BAR_PAD := 5.0        # gap between the dark track and the green fill
var _fill: Panel
var _fill_max_w := 0.0

func _ready():
	print("[BOOT] Loading _ready at ", Time.get_ticks_msec(), " ms since engine start")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vw = get_viewport_rect().size.x
	var vh = get_viewport_rect().size.y

	SplashArt.add_background(self)

	var bar_w = vw * BAR_W_FRAC
	var track = Panel.new()
	track.position = Vector2((vw - bar_w) / 2.0, vh * 0.885)
	track.size = Vector2(bar_w, BAR_H)
	var tsb = StyleBoxFlat.new()
	tsb.bg_color = Color(0.06, 0.05, 0.12, 0.96)
	tsb.set_corner_radius_all(int(BAR_H / 2.0))
	track.add_theme_stylebox_override("panel", tsb)
	add_child(track)

	_fill_max_w = bar_w - BAR_PAD * 2.0
	_fill = Panel.new()
	_fill.position = Vector2(BAR_PAD, BAR_PAD)
	_fill.size = Vector2(0, BAR_H - BAR_PAD * 2.0)
	var fsb = StyleBoxFlat.new()
	fsb.bg_color = SplashArt.GREEN
	fsb.border_color = SplashArt.GREEN_DARK
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(int((BAR_H - BAR_PAD * 2.0) / 2.0))
	_fill.add_theme_stylebox_override("panel", fsb)
	track.add_child(_fill)

	var lbl = Label.new()
	lbl.text = "Loading....."
	lbl.position = Vector2(0, track.position.y + BAR_H + 14.0)
	lbl.size = Vector2(vw, 44)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 30)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	lbl.add_theme_color_override("font_outline_color", SplashArt.BROWN)
	lbl.add_theme_constant_override("outline_size", 8)
	add_child(lbl)
	_run_loading()


func _run_loading():
	var t = create_tween()
	t.tween_method(_set_progress, 0.0, 0.35, LOAD_SECONDS * 0.35).set_trans(Tween.TRANS_SINE)
	t.tween_method(_set_progress, 0.35, 0.8, LOAD_SECONDS * 0.4).set_trans(Tween.TRANS_LINEAR)
	t.tween_method(_set_progress, 0.8, 1.0, LOAD_SECONDS * 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await t.finished
	await get_tree().create_timer(0.25).timeout
	GameData.goto_scene(NEXT_SCENE)


func _set_progress(p: float):
	_fill.size.x = _fill_max_w * clampf(p, 0.0, 1.0)
