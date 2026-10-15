class_name SplashArt
extends RefCounted
# Shared look for the Loading screen + Play screen.

# Put your sky/hills illustration here (any size, portrait). It is scaled to
# COVER the whole screen. If the file isn't there yet, a sky-to-grass
# gradient is drawn instead so nothing breaks.
const BG_PATH := "res://images/backgrounds/splash.png"       # Loading (splash) screen
const PLAY_BG_PATH := "res://images/backgrounds/mainscreen.png"    # Play screen (after loading)

const GREEN := Color(0.42, 0.74, 0.18)
const GREEN_DARK := Color(0.22, 0.42, 0.08)
const BROWN := Color(0.32, 0.14, 0.06)


static func add_background(parent: Control, path: String = BG_PATH) -> void:
	if ResourceLoader.exists(path):
		var tr = TextureRect.new()
		tr.texture = load(path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(tr)
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return

	var g = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 0.86, 1.0])
	g.colors = PackedColorArray([
		Color(0.30, 0.68, 0.97),
		Color(0.72, 0.91, 1.0),
		Color(0.46, 0.76, 0.30),
		Color(0.30, 0.58, 0.18),
	])
	var gt = GradientTexture2D.new()
	gt.gradient = g
	gt.width = 8
	gt.height = 256
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var tr2 = TextureRect.new()
	tr2.texture = gt
	tr2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr2.stretch_mode = TextureRect.STRETCH_SCALE
	tr2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr2)
	tr2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Big green pill button (PLAY / Allow).
static func make_green_button(txt: String, sz: Vector2, font_size: int) -> Button:
	var b = Button.new()
	b.text = txt
	b.custom_minimum_size = sz
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	var sb = StyleBoxFlat.new()
	sb.bg_color = GREEN
	sb.border_color = GREEN_DARK
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(int(sz.y * 0.42))
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 4)
	var sb_pressed = sb.duplicate()
	sb_pressed.bg_color = GREEN.darkened(0.12)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("focus", sb)
	b.add_theme_stylebox_override("pressed", sb_pressed)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_outline_color", GREEN_DARK)
	b.add_theme_constant_override("outline_size", 8)
	UiKit.add_press_bounce(b)
	return b
