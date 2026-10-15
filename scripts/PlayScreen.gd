extends Control
# Second screen: animated GameSplash background + big green PLAY button.
# Tapping PLAY goes to the Main Menu. The "Stay Updated!" popup is handled
# by MainMenu itself (NotificationPopup.show_if_due) on every app open.
#
# BACKGROUND: GameSplash.json is played as a sprite sheet (same method as
# awardsbg_sheet.png / bird_sheet.png), so no Lottie addon is needed.
# If the sheet is missing, the old static mainscreen.png is used instead.

const NEXT_SCENE := "res://scenes/MainMenu.tscn"

# ---- GameSplash animation (rendered from GameSplash.json to one PNG sheet) ----
# These values MUST match GameSplash_sheet.png exactly.
const SPLASH_SHEET := "res://images/appopen/GameSplash_sheet.png"
const SPLASH_FRAMES := 121     # total frames in the sheet
const SPLASH_COLUMNS := 11     # frames per row in the sheet (11 x 11 grid)
const SPLASH_SECONDS := 4.0    # one full loop = 121 frames / 30 fps

var _play_btn: Button
var _busy := false


func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Analytics.screen("play_screen")
	var vw = get_viewport_rect().size.x
	var vh = get_viewport_rect().size.y

	# Animated background; if the sheet isn't in the project, use the old image.
	if not _add_lottie_background():
		SplashArt.add_background(self, SplashArt.PLAY_BG_PATH)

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


# Full-screen looping animation (cover-fit, never stretched). Returns false
# if the sheet file is missing so the caller can fall back to a still image.
# Frame size is read from the texture itself, so any sheet resolution works.
func _add_lottie_background() -> bool:
	if not ResourceLoader.exists(SPLASH_SHEET):
		push_warning("PlayScreen: %s missing - using static background" % SPLASH_SHEET)
		return false
	var sheet: Texture2D = load(SPLASH_SHEET)
	if sheet == null or sheet.get_width() <= 0:
		return false

	var rows = int(ceil(SPLASH_FRAMES / float(SPLASH_COLUMNS)))
	var fw = float(sheet.get_width()) / SPLASH_COLUMNS
	var fh = float(sheet.get_height()) / rows

	var atlas = AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(0, 0, fw, fh)

	var anim = TextureRect.new()
	anim.texture = atlas
	anim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	anim.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	anim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(anim)
	anim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var show_frame = func(f: float):
		var i = clampi(int(f), 0, SPLASH_FRAMES - 1)
		atlas.region = Rect2((i % SPLASH_COLUMNS) * fw, (i / SPLASH_COLUMNS) * fh, fw, fh)

	var t = anim.create_tween().set_loops()
	t.tween_method(show_frame, 0.0, float(SPLASH_FRAMES), SPLASH_SECONDS)
	return true


func _on_play_pressed():
	if _busy:
		return
	_busy = true
	Analytics.track("play_button_click")
	GameData.goto_scene(NEXT_SCENE)
