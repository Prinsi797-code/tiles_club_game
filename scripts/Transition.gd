extends CanvasLayer
# Scene transition overlay: blue gradient + 4 bouncing tiles (loading.png).
# Use:  Transition.go("res://scenes/MainMenu.tscn")
# Add as Autoload named "Transition" (Project Settings -> Globals -> Autoload).

const LOADING_TEX := "res://images/appopen/loading.png"
const DOT_COUNT := 4
const DOT_SIZE := 64.0
const DOT_GAP := 14.0
const FADE := 0.15 
const MIN_SHOW := 0.2
const HOLD_AFTER := 0.25 
const COLOR_TOP := Color("#2877EC")
const COLOR_BOTTOM := Color("#3DB8EF")

var _root: Control
var _dots: Array = []
var _busy := false
var _time := 0.0

func _ready() -> void:
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false
	set_process(false)

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP   # loading me taps block
	add_child(_root)

	var grad = Gradient.new()
	grad.colors = PackedColorArray([COLOR_TOP, COLOR_BOTTOM])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var gt = GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	var bg = TextureRect.new()
	bg.texture = gt
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", int(DOT_GAP))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(row)

	var tex: Texture2D = null
	if ResourceLoader.exists(LOADING_TEX):
		tex = load(LOADING_TEX)

	for i in range(DOT_COUNT):
		var d: Control
		if tex != null:
			var tr = TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			d = tr
		else:
			var p = Panel.new()   # fallback agar image na mile
			var sb = StyleBoxFlat.new()
			sb.bg_color = Color(1, 1, 1, 0.65)
			sb.set_corner_radius_all(14)
			p.add_theme_stylebox_override("panel", sb)
			d = p
		d.custom_minimum_size = Vector2(DOT_SIZE, DOT_SIZE)
		d.pivot_offset = Vector2(DOT_SIZE, DOT_SIZE) / 2.0
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(d)
		_dots.append(d)

func _process(delta: float) -> void:
	_time += delta
	for i in range(_dots.size()):
		var s = 1.0 + 0.25 * sin(_time * 7.0 - i * 0.9)
		_dots[i].scale = Vector2(s, s)


func go(path: String) -> void:
	if _busy:
		return
	_busy = true

	_time = 0.0
	_root.modulate.a = 0.0
	_root.visible = true
	set_process(true)
	var t_in = create_tween()
	t_in.tween_property(_root, "modulate:a", 1.0, FADE)
	await t_in.finished

	# 2) scene ko background thread me load karo
	var start_ms = Time.get_ticks_msec()
	var err = ResourceLoader.load_threaded_request(path)
	if err != OK:
		push_error("Transition: cannot load " + path)
		_finish_hide()
		return
	while true:
		var st = ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			break
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("Transition: load failed " + path)
			_finish_hide()
			return
		await get_tree().process_frame

	var elapsed = (Time.get_ticks_msec() - start_ms) / 1000.0
	if elapsed < MIN_SHOW:
		await get_tree().create_timer(MIN_SHOW - elapsed).timeout

	var packed: PackedScene = ResourceLoader.load_threaded_get(path)
	get_tree().change_scene_to_packed(packed)

	await get_tree().create_timer(HOLD_AFTER).timeout
	var t_out = create_tween()
	t_out.tween_property(_root, "modulate:a", 0.0, FADE)
	await t_out.finished
	_finish_hide()

func _finish_hide() -> void:
	_root.visible = false
	set_process(false)
	_busy = false
