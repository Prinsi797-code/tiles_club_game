class_name MonthAwardPopup
extends Control
# Month ke saare din complete hone par award popup:
# piche ki screen blur + award pop-in + success lottie + "Tap to continue".
#
# Use (GameScreen se):
#   MonthAwardPopup.open(overlay_layer, month, year, func(): ...calendar kholo...)

const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-ExtraBold.ttf"


# Success lottie (confetti) sprite sheet
const SUCCESS_SHEET := "res://images/backgrounds/success_sheet.png"
const SUCCESS_FRAMES := 43
const SUCCESS_COLUMNS := 8
const SUCCESS_FRAME_SIZE := Vector2(500, 340)   # sheet ka ek frame (width x height)
const SUCCESS_SECONDS := 1.42                    # ek loop ka time

const BLUR_LOD := 3.0            # bada number = zyada blur
const DIM_ALPHA := 0.45          # blur ke upar andhera
const AWARD_SIZE_FRAC := 0.62    # award ki width = screen width ka itna hissa
const AWARD_CY_FRAC := 0.40      # award ka vertical center (0 = top, 1 = bottom)
const TAP_Y_FRAC := 0.82         # "Tap to continue" ki jagah (neeche banner ad ke upar)
const TAP_ENABLE_DELAY := 1.2    # itni der baad tap chalega (galti se skip na ho)

const BROWN := Color("#743D1B")
const MONTH_NAMES := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

var _month := 1
var _year := 2026
var _on_continue: Callable = Callable()
var _can_close := false
var _closing := false


static func open(parent: Control, month: int, year: int, on_continue: Callable = Callable()) -> void:
	var p := MonthAwardPopup.new()
	p._month = month
	p._year = year
	p._on_continue = on_continue
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(p)


func _label(text: String, font: Font, px: int) -> Label:
	var l = Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", BROWN)
	l.add_theme_constant_override("outline_size", maxi(6, int(px * 0.16)))
	return l


# Sprite sheet animation (loop = true to chalta rahega, warna ek baar chalke hide)
func _sheet_anim(parent: Control, sheet_path: String, frames: int, columns: int, frame_size: Vector2, center: Vector2, sz: Vector2, seconds: float, loop: bool) -> void:
	if not ResourceLoader.exists(sheet_path):
		push_warning("MonthAwardPopup: %s missing - animation skipped" % sheet_path)
		return
	var atlas = AtlasTexture.new()
	atlas.atlas = load(sheet_path)
	atlas.region = Rect2(Vector2.ZERO, frame_size)

	var anim = TextureRect.new()
	anim.texture = atlas
	anim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	anim.stretch_mode = TextureRect.STRETCH_SCALE
	anim.size = sz
	anim.position = center - sz / 2.0
	anim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(anim)

	var show_frame = func(f: float):
		var i = clampi(int(f), 0, frames - 1)
		atlas.region = Rect2(Vector2((i % columns) * frame_size.x, (i / columns) * frame_size.y), frame_size)

	var t = anim.create_tween()
	if loop:
		t.set_loops()
	t.tween_method(show_frame, 0.0, float(frames), seconds)
	if not loop:
		t.tween_callback(anim.hide)


func _ready() -> void:
	var vp = get_viewport_rect().size
	var vw = vp.x
	var vh = vp.y
	var cx = vw / 2.0
	var cy = vh * AWARD_CY_FRAC
	var award_sz = vw * AWARD_SIZE_FRAC
	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null

	# ---- 1) Blur: piche ki screen ----
	var blur = ColorRect.new()
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh = Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float lod : hint_range(0.0, 5.0) = 0.0;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb;
	COLOR = vec4(c, COLOR.a);
}
"""
	var mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("lod", 0.0)
	blur.material = mat
	add_child(blur)
	blur.create_tween().tween_method(func(v: float): mat.set_shader_parameter("lod", v), 0.0, BLUR_LOD, 0.45)

	# ---- 2) Dim: blur ke upar andhera (blur na chale to bhi achha dikhe) ----
	var dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.08, 0.04, 0.0, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.create_tween().tween_property(dim, "color:a", DIM_ALPHA, 0.45)

	# ---- 4) Award image: pop-in ----
	var award := TextureRect.new()
	var apath = "res://images/award/award%d.png" % _month
	if ResourceLoader.exists(apath):
		award.texture = load(apath)
	award.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	award.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	award.mouse_filter = Control.MOUSE_FILTER_IGNORE
	award.size = Vector2(award_sz, award_sz)
	award.position = Vector2(cx, cy) - award.size / 2.0
	award.pivot_offset = award.size / 2.0
	award.scale = Vector2.ZERO
	award.rotation_degrees = -12.0
	add_child(award)

	var pop = award.create_tween().set_parallel(true)
	pop.tween_property(award, "scale", Vector2.ONE, 0.6).set_delay(0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(award, "rotation_degrees", 0.0, 0.6).set_delay(0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.chain().tween_callback(func():
		if not is_instance_valid(award):
			return
		var idle = award.create_tween().set_loops()
		idle.tween_property(award, "scale", Vector2(1.04, 1.04), 0.8).set_trans(Tween.TRANS_SINE)
		idle.tween_property(award, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)
	)

	# ---- 5) Success lottie (award pop hote hi), award ke upar ----
	var holder = Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	get_tree().create_timer(0.35).timeout.connect(func():
		if is_instance_valid(holder):
			_sheet_anim(holder, SUCCESS_SHEET, SUCCESS_FRAMES, SUCCESS_COLUMNS, SUCCESS_FRAME_SIZE,
				Vector2(cx, vh * 0.42), Vector2(vw, vw * SUCCESS_FRAME_SIZE.y / SUCCESS_FRAME_SIZE.x), SUCCESS_SECONDS, true)
	)

	# ---- 6) Texts ----
	var title_fs = int(vw * 0.075)
	var title = _label("Congratulations!", font, title_fs)
	title.position = Vector2(0, cy + award_sz / 2.0 + vw * 0.02)
	title.size = Vector2(vw, title_fs * 1.5)
	add_child(title)

	var sub_fs = int(vw * 0.048)
	var sub = _label("%s Award Unlocked" % MONTH_NAMES[clampi(_month - 1, 0, 11)], font, sub_fs)
	sub.position = Vector2(0, title.position.y + title.size.y)
	sub.size = Vector2(vw, sub_fs * 1.5)
	add_child(sub)

	# ---- 7) "Tap to continue" ----
	var tap_fs = int(vw * 0.045)
	var tap = _label("Tap to continue", font, tap_fs)
	tap.position = Vector2(0, vh * TAP_Y_FRAC - tap_fs * 0.8)
	tap.size = Vector2(vw, tap_fs * 1.6)
	add_child(tap)

	# title / sub / tap thodi der baad fade-in
	for n in [title, sub, tap]:
		n.modulate.a = 0.0
		n.create_tween().tween_property(n, "modulate:a", 1.0, 0.35).set_delay(0.9)
	var pulse = tap.create_tween().set_loops()
	pulse.tween_interval(1.25)
	pulse.tween_property(tap, "modulate:a", 0.45, 0.8)
	pulse.tween_property(tap, "modulate:a", 1.0, 0.8)

	# ---- 8) Poori screen par tap ----
	var tap_btn = Button.new()
	tap_btn.flat = true
	tap_btn.focus_mode = Control.FOCUS_NONE
	tap_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap_btn.pressed.connect(_close)
	add_child(tap_btn)

	get_tree().create_timer(TAP_ENABLE_DELAY).timeout.connect(func(): _can_close = true)


func _close() -> void:
	if _closing or not _can_close:
		return
	_closing = true
	var t = create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.25)
	t.tween_callback(func():
		if _on_continue.is_valid():
			_on_continue.call()
		queue_free()
	)
