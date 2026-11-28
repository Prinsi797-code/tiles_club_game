extends Control
# Second screen: sky + clouds + birds + scenery (SkyScene "main"), logo.png on top,
# and a big green PLAY button. Tapping PLAY goes to the Main Menu.
# The "Stay Updated!" popup is handled by MainMenu itself (NotificationPopup.show_if_due).
#
# Koi lottie / sprite-sheet ya purani background image use nahi hoti.

const NEXT_SCENE := "res://scenes/MainMenu.tscn"

#const LOGO_PATH := "res://images/home/logo.png"
const LOGO_W_FRAC := 0.58      # logo ki width / screen width (bada = bada logo)
const LOGO_Y_FRAC := 0.035     # logo ka top, screen height ka hissa (kam = aur upar)

var _play_btn: Button
var _busy := false


func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Analytics.screen("play_screen")
	var vw = get_viewport_rect().size.x
	var vh = get_viewport_rect().size.y

	# sky + clouds + birds + scenery (main.png)
	SkyScene.build(self, "main")


	var sz = Vector2(min(420.0, vw - 120.0), 104.0)
	_play_btn = SplashArt.make_green_button("PLAY", sz, 48)
	_play_btn.add_theme_color_override("font_outline_color", Color("#3F5E2C"))
	_play_btn.add_theme_constant_override("outline_size", 14)
	_play_btn.add_theme_font_override("font", load("res://fonts/Baloo_Bhai_2/static/BalooBhai2-ExtraBold.ttf"))
	_play_btn.add_theme_font_size_override("font_size", 62)
	_play_btn.position = Vector2((vw - sz.x) / 2.0, vh * 0.78)
	_play_btn.pivot_offset = sz / 2.0
	_play_btn.pressed.connect(_on_play_pressed)
	add_child(_play_btn)

	# gentle "tap me" pulse
	var t = create_tween().set_loops()
	t.tween_property(_play_btn, "scale", Vector2(1.04, 1.04), 0.7).set_trans(Tween.TRANS_SINE)
	t.tween_property(_play_btn, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)

func _on_play_pressed():
	if _busy:
		return
	_busy = true
	Analytics.track("play_button_click")
	GameData.goto_scene(NEXT_SCENE)
