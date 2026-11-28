class_name SplashArt
extends RefCounted
# Shared look for the Loading screen + Play screen.
# Background ab SkyScene banata hai (sky color + clouds + birds + bottom scenery).

const BG_PATH := "res://images/home/main.png"        # Loading (splash) screen
const PLAY_BG_PATH := "res://images/home/main.png"     # Play screen (tiles wali scenery)
const BTN_PATH := "res://images/backgrounds/level.png" # green button art (PLAY / Allow)

const GREEN := Color(0.42, 0.74, 0.18)
const GREEN_DARK := Color(0.22, 0.42, 0.08)
const BROWN := Color(0.32, 0.14, 0.06)


# Purane callers same rehte hain: add_background(self) ya add_background(self, PLAY_BG_PATH)
static func add_background(parent: Control, path: String = BG_PATH) -> void:
	var kind := "main" if path == PLAY_BG_PATH else "splash"
	SkyScene.build(parent, kind)


# Big green pill button (PLAY / Allow). Background = level.png.
static func make_green_button(txt: String, sz: Vector2, font_size: int) -> Button:
	var b = Button.new()
	b.text = txt
	b.custom_minimum_size = sz
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE

	if ResourceLoader.exists(BTN_PATH):
		var st = StyleBoxTexture.new()
		st.texture = load(BTN_PATH)
		var st_pressed = st.duplicate()
		st_pressed.modulate_color = Color(0.85, 0.85, 0.85, 1.0)
		var st_disabled = st.duplicate()
		st_disabled.modulate_color = Color(0.6, 0.6, 0.6, 0.85)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("focus", st)
		b.add_theme_stylebox_override("pressed", st_pressed)
		b.add_theme_stylebox_override("disabled", st_disabled)
	else:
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
