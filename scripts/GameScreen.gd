extends Control
# Gameplay screen: layered tile board, 7-slot tray, match-3 logic,
# undo / hint / shuffle powerups, win / lose popups.

const TILE_SCENE = preload("res://scenes/Tile.tscn")
const SPACING_X = 1.0
const SPACING_Y = 1.0
const SPACING_RATIO = 0.82
const TRAY_SIZE = 7

# ---- FIXED TILE SIZE (har level me same) ----
# Tile ki width = board width * TILE_W_FRAC (TILE_W_MIN..TILE_W_MAX ke beech).
# Bada chahiye to TILE_W_FRAC badhao (0.13), chhota chahiye to kam karo (0.10).
const TILE_W_FRAC := 0.18
const TILE_W_MIN := 110.0
const TILE_W_MAX := 240.0
# Overlap ki limit (0.3 = tiles sirf 30% alag, baaki upar-niche).
# Bada level fit karne ke liye tiles overlap hongi, chhoti nahi hongi.
# Overlap zyada lage to 0.5 kar do.
const OVERLAP_MIN_STEP := 0.40

const BACK_IMG = "res://images/backgrounds/backbutton.png"   # header back button image
const SETTINGS_IMG = "res://images/backgrounds/setting.png"   # header settings button image
const COIN_PILL_IMG = "res://images/backgrounds/Rectangle.png"  # coin counter dark pill
const COIN_ICON_IMG = "res://images/backgrounds/coin.png"       # coin counter icon
const WISDOM_ICON_IMG = "res://images/backgrounds/wisdom.png"   # wisdom counter icon (header center)
const TRAY_MOVE_DURATION := 0.24
const UNDO_UNLOCK_LEVEL := 2
const SHUFFLE_UNLOCK_LEVEL := 3
const HINT_UNLOCK_LEVEL := 4

const SYMBOL_CODES = ["CH", "LM", "WM", "TU", "BL", "DR", "LT", "BN", "IC", "KW"]
const SYMBOL_COLORS = [
	Color(0.85, 0.15, 0.25), Color(0.95, 0.8, 0.15), Color(0.25, 0.7, 0.35),
	Color(0.9, 0.35, 0.55), Color(0.85, 0.65, 0.1), Color(0.25, 0.65, 0.9),
	Color(0.95, 0.55, 0.1), Color(0.6, 0.35, 0.85), Color(0.9, 0.3, 0.5),
	Color(0.5, 0.35, 0.2),
]

var SYMBOLS = []

# "LOW ON SPACE!" warning - shown when only 1 free tray slot is left.
var low_space_badge: Control

static func _format_coins(n: int) -> String:
	if n < 10000:
		return str(n)
	var v: float
	var suffix: String
	if n < 1000000:
		v = floor(n / 100.0) / 10.0
		suffix = "K"
	else:
		v = floor(n / 100000.0) / 10.0
		suffix = "M"
	var t = "%.1f" % v
	if t.ends_with(".0"):
		t = t.substr(0, t.length() - 2)
	return t + suffix


func _build_symbols():
	SYMBOLS.clear()
	var images = GameData.get_active_tile_images()
	var image_urls = GameData.get_active_tile_image_urls()
	for i in range(SYMBOL_CODES.size()):
		SYMBOLS.append({
			"code": SYMBOL_CODES[i],
			"color": SYMBOL_COLORS[i],
			"image": images[i] if i < images.size() else "",
			"image_url": image_urls[i] if i < image_urls.size() else "",
		})

var board_tiles: Array = []
var tray_slots: Array = []
var tray_order: Array = []
var tray_history: Array = []
var tray_slot_positions: Array = []
var tray_slot_panels: Array = []

var board_container: Control
var tray_container: Control
var tray_slot_x: Array = []
var tray_slot_y: float = 0.0
var tray_slot_size: float = 0.0
var tray_slot_h: float = 0.0
var tray_slot_w: float = 0.0
var tray_slot_gap: float = 6.0
var tray_bar_node: Panel
var tray_bar_pad: float = 10.0
var tray_top_y: float = 0.0
var board_bottom_y: float = 0.0
var board_tile_w: float = 0.0
var tray_tile_w: float = 0.0
var tile_aspect: float = 1.0
var progression_fill: int = 0
var progression_squares: Array = []
var level_points_earned: int = 0

var coins_label: Label
const COIN_SHOW_MIN := 100   # coin counter is visible only when coins >= this
var coin_panel: Control
var wisdom_label: Label      # header-center wisdom counter number
const WISDOM_SHOW_MIN := 100   # wisdom pill is visible only when wisdom >= this
var wisdom_panel: Control
var undo_label: Label
var hint_label: Label
var shuffle_label: Label
var level_title_label: Label
var toast_label: Label
var overlay_layer: Control

# Hint button reference + "hint is currently tapping tiles" flag.
var hint_btn_node: Button
var _hint_busy := false

const FAST_MATCH_MAX_GAP_MS := 2500

# ---------------------------------------------------------------
# Praise animations (rendered from great.json / amazing.json /
# congratulations.json to sprite sheets, same method as bird_sheet.png).
# Values MUST match the PNG sheets in res://images/lotties/.
#   frames        = total frames in the sheet
#   cols          = frames per row
#   play_seconds  = how long the animation takes (bigger = slower)
#   hold          = extra time the last frame stays before fading out
# ---------------------------------------------------------------
const PRAISE_SHEETS := {
	"great": {"path": "res://images/lotties/great_sheet.png", "frames": 46, "cols": 7, "play_seconds": 1.5, "hold": 0.6},
	"amazing": {"path": "res://images/lotties/amazing_sheet.png", "frames": 46, "cols": 7, "play_seconds": 1.5, "hold": 0.7},
	"congratulation": {"path": "res://images/lotties/congratulation_sheet.png", "frames": 151, "cols": 10, "play_seconds": 3.0, "hold": 0.6},
}
const PRAISE_MAX_W := 420.0   # on-screen width of the praise animation

var praise_rect: TextureRect
var _praise_tween: Tween
var _praise_frame_tween: Tween
var _praise_token: int = 0
var _last_match_time_ms: int = -1
var _fast_match_streak: int = 0

# ---------------------------------------------------------------
# Fast-play sparrow (images/lotties/newsparrow_sheet.png)
# Sheet: 9 cols x 9 rows, 81 frames, 25 fps, cell 472x168 (wide frame).
# The sheet holds the WHOLE Lottie (fly in -> hover -> fly out), so the
# sprite is NOT moved by a tween - the animation itself does the flying.
# ---------------------------------------------------------------
const BIRD_SHEET_PATH := "res://images/lotties/newsparrow_sheet.png"
const BIRD_SHEET_COLS := 9
const BIRD_SHEET_ROWS := 9
const BIRD_FRAME_COUNT := 81
const BIRD_FPS := 25.0
const BIRD_MIN_STREAK := 2
const BIRD_HEIGHT_FRAC := 0.5    # vertical position, 0.5 = middle of the screen
const BIRD_WIDTH_FRAC := 1.0     # frame width / screen width (bigger = bigger sparrow)
var _bird_sprite: Sprite2D
var _bird_tween: Tween

# ---- Analytics (Firebase) ----
var _level_start_ms: int = 0
var _tap_count: int = 0
var _fail_count: int = 0

func _ready():
	Analytics.screen("game")
	_build_symbols()
	_build_ui()
	generate_level()
	_fade_in()
	
func _fade_in():
	modulate.a = 0.0
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.25)

const BG_DIM_ALPHA := 0.0   # 0 = art as is; raise (e.g. 0.25) to darken it behind the tiles

func _add_game_background():
	var path = GameData.get_game_background_path()
	if not ResourceLoader.exists(path):
		UiKit.add_image_background(self, Color(0.04, 0.08, 0.16))   # old fallback
		return
	var bg = TextureRect.new()
	bg.texture = load(path)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	if BG_DIM_ALPHA > 0.0:
		var dim = ColorRect.new()
		dim.color = Color(0.03, 0.07, 0.14, BG_DIM_ALPHA)
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dim)


func _exit_tree() -> void:
	# FIX: leaving this screen by ANY route (back button, phone back gesture,
	# HOME, scene change) must clear the daily-challenge flag, otherwise the
	# main-menu "Level" button keeps opening the daily challenge.
	# (Calendar's Play sets it to true again right before opening GameScreen.)
	GameData.is_daily_challenge = false
	AdManager.hide_level_banner()


# Coin counter rule: visible only when the player has at least
# COIN_SHOW_MIN (100) coins - same in normal levels and Daily Challenge.
func _should_show_coins() -> bool:
	return GameData.coins >= COIN_SHOW_MIN


# Wisdom ka jo bhi variable GameData me ho, yahan se mil jayega.
# Agar tumhare GameData me naam kuch aur hai to is list me add kar do.
func _get_wisdom() -> int:
	for prop in ["wisdom_points", "wisdom", "total_wisdom"]:
		if prop in GameData:
			return int(GameData.get(prop))
	return 0


# Wisdom pill rule: visible only when wisdom >= WISDOM_SHOW_MIN (100).
func _should_show_wisdom() -> bool:
	return _get_wisdom() >= WISDOM_SHOW_MIN


# Header ke beech wala wisdom counter: dark pill + left me icon + number.
func _make_wisdom_pill(pos: Vector2, pill_w: float, pill_h: float, icon_sz: float, overlap: float) -> void:
	var panel = Control.new()
	wisdom_panel = panel
	panel.position = pos
	panel.size = Vector2(pill_w, pill_h)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	var bg = TextureRect.new()
	bg.texture = load(COIN_PILL_IMG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(bg)

	wisdom_label = Label.new()
	wisdom_label.text = _format_coins(_get_wisdom())
	var text_left = icon_sz * (447.0 / 512.0) - overlap
	wisdom_label.position = Vector2(text_left, 0)
	wisdom_label.size = Vector2(pill_w - text_left, pill_h)
	wisdom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wisdom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wisdom_label.clip_text = false
	wisdom_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	wisdom_label.add_theme_font_size_override("font_size", 30)
	wisdom_label.add_theme_color_override("font_color", Color(1, 1, 1))
	wisdom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(wisdom_label)

	if ResourceLoader.exists(WISDOM_ICON_IMG):
		var icon = TextureRect.new()
		icon.texture = load(WISDOM_ICON_IMG)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(icon_sz, icon_sz)
		icon.position = Vector2(-overlap, (pill_h - icon_sz) / 2.0)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(icon)

	
func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_add_game_background()
	var vp = get_viewport_rect().size
	var vw = size.x if size.x > 1.0 else vp.x
	var vh = size.y if size.y > 1.0 else vp.y
	var y_shift = UiKit.HEADER_TOP - 24.0
	var hdr_btn_sz = 96.0
	var hdr_spacing = 108.0
	var back_btn: Button
	if ResourceLoader.exists(BACK_IMG):
		back_btn = UiKit.make_image_button(Vector2(20, UiKit.HEADER_TOP), hdr_btn_sz, BACK_IMG, "<")
	else:
		back_btn = UiKit.make_plate_button("<", Vector2(20, UiKit.HEADER_TOP), hdr_btn_sz, "res://images/tiles/back.png", UiKit.PLATE_ICON_FRAC)
	# FIX: reset the daily-challenge flag when going back to the menu.
	back_btn.pressed.connect(func():
		Analytics.track("level_quit", _ev({"seconds": _elapsed_sec(), "taps": _tap_count}))
		GameData.is_daily_challenge = false
		GameData.goto_scene("res://scenes/MainMenu.tscn")
	)
	add_child(back_btn)
	var pill_h = 76.0
	var pill_w = 176.0
	var coin_sz = 80.0
	var coin_overlap = 22.0   # how far the coin sticks out left of the pill (smaller = coin sits further inside)
	var pill_pos = Vector2(vw - 20 - pill_w, UiKit.HEADER_TOP + (hdr_btn_sz - pill_h) / 2.0)

	coin_panel = Control.new()
	coin_panel.position = pill_pos
	coin_panel.size = Vector2(pill_w, pill_h)
	coin_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(coin_panel)

	var pill_bg = TextureRect.new()
	pill_bg.texture = load(COIN_PILL_IMG)
	pill_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pill_bg.stretch_mode = TextureRect.STRETCH_SCALE
	pill_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	pill_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_panel.add_child(pill_bg)

	coins_label = Label.new()
	coins_label.text = _format_coins(GameData.coins)
	var coin_right = coin_sz * (447.0 / 512.0) - coin_overlap
	coins_label.position = Vector2(coin_right, 0)
	coins_label.size = Vector2(pill_w - coin_right, pill_h)
	coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coins_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coins_label.clip_text = false
	coins_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	coins_label.add_theme_font_size_override("font_size", 30)
	coins_label.add_theme_color_override("font_color", Color(1, 1, 1))
	coins_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_panel.add_child(coins_label)

	var coin_icon = TextureRect.new()
	coin_icon.texture = load(COIN_ICON_IMG)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_icon.size = Vector2(coin_sz, coin_sz)
	coin_icon.position = Vector2(-coin_overlap, (pill_h - coin_sz) / 2.0)
	coin_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_panel.add_child(coin_icon)

	# Hidden until the player has COIN_SHOW_MIN coins (no pop animation on first build).
	coin_panel.visible = _should_show_coins()

	# Wisdom pill - header ke beech me. Hidden until wisdom >= WISDOM_SHOW_MIN
	# (no pop animation on first build).
	var wis_pos = Vector2((vw - pill_w) / 2.0, pill_pos.y)
	_make_wisdom_pill(wis_pos, pill_w, pill_h, coin_sz, coin_overlap)
	wisdom_panel.visible = _should_show_wisdom()

	level_title_label = Label.new()
	level_title_label.text = ("Daily Challenge - " + GameData.daily_challenge_date) if GameData.is_daily_challenge else ("Level " + str(GameData.level))
	level_title_label.position = Vector2(0, 112 + y_shift)
	level_title_label.size = Vector2(vw, 54)
	level_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var level_font: Font = _load_daily_win_font()
	if level_font:
		level_title_label.add_theme_font_override("font", level_font)
	level_title_label.add_theme_font_size_override("font_size", 40)
	level_title_label.add_theme_color_override("font_color", Color(1, 1, 1))
	level_title_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
	level_title_label.add_theme_constant_override("outline_size", 4)
	add_child(level_title_label)
	
	var btn_size = clampf(vw * 0.165, 94.0, 128.0)
	var bottom_pad = max(vh * 0.10, 190.0)
	var btn_y = vh - bottom_pad - btn_size
	var btn_spacing = clampf(vw * 0.085, 36.0, 80.0)

	# Daily Challenge title stays at the TOP (same spot as the level title),
	# just smaller and in the bold font.
	if GameData.is_daily_challenge:
		var title_font: Font = _load_daily_win_font()   # Baloo Bhai 2 Bold
		if title_font:
			level_title_label.add_theme_font_override("font", title_font)
		level_title_label.add_theme_font_size_override("font_size", 28)   # smaller: try 24
		level_title_label.add_theme_constant_override("outline_size", 5)

	var tray_pad = 6.0
	var slot_gap = 6.0
	var tray_max_w = min(vw - 16.0, 760.0)
	var slot_size = floor((tray_max_w - 2 * tray_pad - (TRAY_SIZE - 1) * slot_gap) / TRAY_SIZE)
	tray_slot_size = slot_size
	var tray_inner_w = TRAY_SIZE * slot_size + (TRAY_SIZE - 1) * slot_gap
	var tray_bar_w = tray_inner_w + 2 * tray_pad
	var tray_bar_h = slot_size + 2 * tray_pad
	var tray_top = 190.0 + y_shift

	tray_container = Control.new()
	tray_container.position = Vector2(0, tray_top)
	tray_container.size = Vector2(vw, tray_bar_h)
	add_child(tray_container)

	var tray_bar = Panel.new()
	tray_bar.position = Vector2((vw - tray_bar_w) / 2.0, 0)
	tray_bar.size = Vector2(tray_bar_w, tray_bar_h)
	tray_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tray_sb = StyleBoxFlat.new()
	tray_sb.bg_color = Color(0.10, 0.17, 0.36, 0.95)
	tray_sb.set_corner_radius_all(int(tray_bar_h * 0.3))
	tray_sb.border_width_left = 5
	tray_sb.border_width_top = 5
	tray_sb.border_width_right = 5
	tray_sb.border_width_bottom = 5
	tray_sb.border_color = Color(0.22, 0.60, 1.0, 1.0)
	tray_bar.add_theme_stylebox_override("panel", tray_sb)
	tray_bar.visible = false   # hide background + border behind the 7 slots (only the boxes remain)
	tray_container.add_child(tray_bar)
	tray_bar_node = tray_bar
	tray_bar_pad = tray_pad
	tray_slot_gap = slot_gap
	tray_top_y = tray_top

	var board_top = tray_top + tray_bar_h + 24.0
	var board_w_avail = vw - 24.0
	var board_h_avail = max(300.0, (btn_y - 24.0) - board_top)
	board_bottom_y = btn_y - 24.0
	board_container = Control.new()
	board_container.position = Vector2((vw - board_w_avail) / 2.0, board_top)
	board_container.size = Vector2(board_w_avail, board_h_avail)
	add_child(board_container)

	var tray_start_x = (vw - tray_inner_w) / 2.0
	tray_slot_y = tray_pad
	for i in range(TRAY_SIZE):
		var slot = Panel.new()
		var sx = tray_start_x + i * (slot_size + slot_gap)
		slot.position = Vector2(sx, tray_pad)
		slot.size = Vector2(slot_size, slot_size)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb_empty = StyleBoxFlat.new()
		var SLOT_BG := Color(0, 0, 0, 0.38)
		sb_empty.bg_color = SLOT_BG
		sb_empty.set_corner_radius_all(int(slot_size * 0.16))
		sb_empty.set_border_width_all(2)
		sb_empty.border_color = Color(1, 1, 1, 0.14)   # faint outline so empty slots stay visible
		var sb_filled = sb_empty.duplicate()
		sb_filled.bg_color = SLOT_BG
		slot.set_meta("sb_empty", sb_empty)
		slot.set_meta("sb_filled", sb_filled)
		slot.add_theme_stylebox_override("panel", sb_empty)
		tray_container.add_child(slot)
		tray_slot_x.append(sx)
		# Re-centred for the real tile size in generate_level().
		tray_slot_positions.append(Vector2(sx, tray_pad))
		tray_slots.append(null)
		tray_slot_panels.append(slot)

	# ---------- Bottom action buttons ----------
	var total_btn_w = 3 * btn_size + 2 * btn_spacing
	var bstart_x = (vw - total_btn_w) / 2.0

	var undo_btn = UiKit.make_image_button(Vector2(bstart_x, btn_y), btn_size, "res://images/backgrounds/back.png", "UNDO")
	undo_btn.pressed.connect(_on_undo_pressed)
	add_child(undo_btn)
	undo_label = CountBadge.make(undo_btn, GameData.undo_count)
	_apply_power_lock(undo_btn, undo_label, UNDO_UNLOCK_LEVEL)

	var hint_btn = UiKit.make_image_button(Vector2(bstart_x + btn_size + btn_spacing, btn_y), btn_size, "res://images/backgrounds/magic.png", "HINT")
	hint_btn.pressed.connect(_on_hint_pressed)
	add_child(hint_btn)
	hint_btn_node = hint_btn
	hint_label = CountBadge.make(hint_btn, GameData.hint_count)
	_apply_power_lock(hint_btn, hint_label, HINT_UNLOCK_LEVEL)

	var shuffle_btn = UiKit.make_image_button(Vector2(bstart_x + 2 * (btn_size + btn_spacing), btn_y), btn_size, "res://images/backgrounds/suffle.png", "MIX")
	shuffle_btn.pressed.connect(_on_shuffle_pressed)
	add_child(shuffle_btn)
	shuffle_label = CountBadge.make(shuffle_btn, GameData.shuffle_count)
	_apply_power_lock(shuffle_btn, shuffle_label, SHUFFLE_UNLOCK_LEVEL)

	# ---------- Small banner ad, pinned to the bottom of the screen ----------
	AdManager.show_level_banner_if_enabled()

	# ---------- Toast ----------
	toast_label = Label.new()
	toast_label.text = ""
	toast_label.position = Vector2(0, btn_y - 58.0)
	toast_label.size = Vector2(vw, 40)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 20)
	toast_label.add_theme_color_override("font_color", Color(1, 1, 1))
	toast_label.modulate.a = 0.0
	add_child(toast_label)

	overlay_layer = Control.new()
	overlay_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	overlay_layer.z_index = 4080
	add_child(overlay_layer)

	praise_rect = TextureRect.new()
	praise_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	praise_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	praise_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	praise_rect.visible = false
	praise_rect.modulate.a = 0.0
	praise_rect.z_index = 500
	overlay_layer.add_child(praise_rect)

	# ---------- "LOW ON SPACE!" warning badge ----------
	low_space_badge = Panel.new()
	var badge_w = 260.0
	var badge_h = 52.0
	low_space_badge.size = Vector2(badge_w, badge_h)
	low_space_badge.position = Vector2((vw - badge_w) / 2.0, tray_top + tray_bar_h + 6.0)
	low_space_badge.pivot_offset = Vector2(badge_w / 2.0, badge_h / 2.0)
	low_space_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low_space_badge.visible = false
	var lsb = StyleBoxFlat.new()
	lsb.bg_color = Color(0.85, 0.05, 0.05)
	lsb.set_corner_radius_all(int(badge_h / 2.0))
	lsb.border_width_left = 3
	lsb.border_width_top = 3
	lsb.border_width_right = 3
	lsb.border_width_bottom = 3
	lsb.border_color = Color(1, 0.35, 0.35)
	low_space_badge.add_theme_stylebox_override("panel", lsb)
	var ls_lbl = Label.new()
	ls_lbl.text = "LOW ON SPACE!"
	ls_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	ls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ls_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ls_lbl.add_theme_font_size_override("font_size", 24)
	ls_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	ls_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low_space_badge.add_child(ls_lbl)
	overlay_layer.add_child(low_space_badge)


# Shows the red "LOW ON SPACE!" badge when exactly 1 tray slot is free,
# hides it otherwise. Call after anything that changes tray_order.
func _update_low_space_warning():
	if not is_instance_valid(low_space_badge) or not is_instance_valid(tray_container):
		return
	var free_slots = TRAY_SIZE - tray_order.size()
	var should_show = free_slots == 1
	if should_show:
		low_space_badge.position.y = tray_container.position.y + tray_container.size.y + 6.0
	if should_show == low_space_badge.visible:
		return
	low_space_badge.visible = should_show
	if should_show:
		low_space_badge.scale = Vector2(0.7, 0.7)
		var t = create_tween()
		t.tween_property(low_space_badge, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Shows the top-right coin counter per _should_show_coins() (always in
# Daily Challenge, otherwise only with COIN_SHOW_MIN+ coins).
# Called from _refresh_counters().
func _update_coin_visibility():
	if not is_instance_valid(coin_panel):
		return
	var should_show = _should_show_coins()
	if should_show == coin_panel.visible:
		return
	coin_panel.visible = should_show
	if should_show:
		# small pop animation the moment it appears
		coin_panel.pivot_offset = coin_panel.size / 2.0
		coin_panel.scale = Vector2(0.7, 0.7)
		var t = create_tween()
		t.tween_property(coin_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Shows the header-center wisdom counter per _should_show_wisdom()
# (only once wisdom >= WISDOM_SHOW_MIN). Called from _refresh_counters().
func _update_wisdom_visibility():
	if not is_instance_valid(wisdom_panel):
		return
	var should_show = _should_show_wisdom()
	if should_show == wisdom_panel.visible:
		return
	wisdom_panel.visible = should_show
	if should_show:
		# small pop animation the moment it appears
		wisdom_panel.pivot_offset = wisdom_panel.size / 2.0
		wisdom_panel.scale = Vector2(0.7, 0.7)
		var t = create_tween()
		t.tween_property(wisdom_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------
# Level generation (layered mahjong-style stack)
# ---------------------------------------------------------------

const LEVEL_SHAPES = LevelShapes.SHAPES

func _get_level_layout(level: int) -> Dictionary:
	if GameData.level_design_by_number.has(level):
		var d = GameData.level_design_by_number[level]
		return {
			"grid_size": d["grid_size"],
			"layer_count": d["layer_count"],
			"shape_id": d["shape_id"],
			"organic_seed": level * 104729,
			"target_tiles": 9999,  # authored levels aren't trimmed
		}
	return LevelShapes.get_layout_for_level(level)

func _get_daily_layout() -> Dictionary:
	var day_index = 0
	var date_str = GameData.daily_challenge_date
	if date_str != "":
		day_index = int(Time.get_unix_time_from_datetime_string(date_str + " 00:00:00") / 86400.0)
	var shape_id = LEVEL_SHAPES[day_index % LEVEL_SHAPES.size()]
	
	return LevelShapes.layout_for_shape(shape_id, 48, 4)

func _compute_tile_aspect() -> float:
	var total := 0.0
	var n := 0
	for s in SYMBOLS:
		var tex: Texture2D = null
		var url = str(s.get("image_url", ""))
		var path = str(s.get("image", ""))
		if url != "":
			tex = RemoteAssets.get_cached_texture(url)
		elif path != "" and ResourceLoader.exists(path):
			tex = load(path)
		if tex != null and tex.get_width() > 0:
			total += float(tex.get_height()) / float(tex.get_width())
			n += 1
	if n == 0:
		return 1.0
	return clampf(total / n, 0.8, 1.4)
	
var _content_frac_cache: Rect2 = Rect2()
var _content_frac_ready := false
func _tile_content_frac() -> Rect2:
	if _content_frac_ready:
		return _content_frac_cache
	var result := Rect2(0, 0, 1, 1)
	for s in SYMBOLS:
		var tex: Texture2D = null
		var url = str(s.get("image_url", ""))
		var path = str(s.get("image", ""))
		if url != "":
			tex = RemoteAssets.get_cached_texture(url)
		elif path != "" and ResourceLoader.exists(path):
			tex = load(path)
		if tex == null or tex.get_width() <= 0:
			continue
		var img: Image = tex.get_image()
		if img == null:
			continue
		if img.is_compressed() and img.decompress() != OK:
			continue
		var r = img.get_used_rect()
		if r.size.x > 0 and r.size.y > 0:
			result = Rect2(float(r.position.x) / img.get_width(), float(r.position.y) / img.get_height(), float(r.size.x) / img.get_width(), float(r.size.y) / img.get_height())
			_content_frac_cache = result
			_content_frac_ready = true
			return result
	return result

const TRAY_SLOT_V_MARGIN := 3.0   # space between tile and slot edge (all 4 sides); 0 = tile touches the edge
func _fit_tray(tile_w: float, tile_h: float, content: Rect2 = Rect2(0, 0, 1, 1)) -> void:
	if tray_bar_node == null or tray_slot_size <= 0.0:
		return
	var m = TRAY_SLOT_V_MARGIN
	tray_slot_w = tile_w * content.size.x + 2.0 * m
	tray_slot_h = tile_h * content.size.y + 2.0 * m
	var vw = tray_container.size.x
	var inner_w = TRAY_SIZE * tray_slot_w + (TRAY_SIZE - 1) * tray_slot_gap
	var bar_w = inner_w + 2.0 * tray_bar_pad
	var bar_h = tray_slot_h + 2.0 * tray_bar_pad
	tray_bar_node.position.x = (vw - bar_w) / 2.0
	tray_bar_node.size = Vector2(bar_w, bar_h)
	var sb = tray_bar_node.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		sb.set_corner_radius_all(int(bar_h * 0.3))
	tray_container.size.y = bar_h
	var start_x = (vw - inner_w) / 2.0
	for i in range(TRAY_SIZE):
		var sx = start_x + i * (tray_slot_w + tray_slot_gap)
		tray_slot_x[i] = sx
		var panel: Panel = tray_slot_panels[i]
		panel.position = Vector2(sx, tray_slot_y)
		panel.size = Vector2(tray_slot_w, tray_slot_h)
		tray_slot_positions[i] = Vector2(sx + m - tile_w * content.position.x, tray_slot_y + m - tile_h * content.position.y)
	var board_top = tray_top_y + bar_h + 24.0
	board_container.position.y = board_top
	board_container.size.y = max(300.0, board_bottom_y - board_top)

const SOLVABLE_DEALING := true

func generate_level():
	for c in board_tiles:
		if is_instance_valid(c):
			c.queue_free()
	board_tiles.clear()

	for c in tray_container.get_children():
		if not (c is Panel):
			c.queue_free()
	tray_slots.clear()
	for i in range(TRAY_SIZE):
		tray_slots.append(null)
	tray_order.clear()
	tray_history.clear()
	_hint_busy = false
	_update_low_space_warning()

	var layout = _get_daily_layout() if GameData.is_daily_challenge else _get_level_layout(GameData.level)
	var size = layout["grid_size"]
	var layer_count = layout["layer_count"]
	var shape_id = layout["shape_id"]
	var organic_seed = layout.get("organic_seed", 0)
	var target_tiles = layout.get("target_tiles", 9999)

	var positions: Array = layout.get("positions", [])
	if positions.is_empty():
		positions = LevelShapes.build_positions(shape_id, size, layer_count, organic_seed)
		if positions.size() < 9 and shape_id != "diamond":
			positions = LevelShapes.build_positions("diamond", size, layer_count, organic_seed)
		positions = LevelShapes.trim_to_cap(positions, target_tiles)
	else:
		positions = positions.duplicate()
	var total = positions.size()
	
	positions.sort_custom(func(a, b):
		if a["layer"] != b["layer"]:
			return a["layer"] < b["layer"]
		if a["row"] != b["row"]:
			return a["row"] < b["row"]
		return a["col"] < b["col"])

	var bag = []
	if SOLVABLE_DEALING:
		bag = LevelShapes.deal_types(positions, SYMBOLS.size(), randi())
	else:
		var triples = total / 3
		for i in range(triples):
			var type_idx = i % SYMBOLS.size()
			bag.append(type_idx)
			bag.append(type_idx)
			bag.append(type_idx)
		bag.shuffle()

	var min_col = 999.0
	var max_col = -999.0
	var min_row = 999.0
	var max_row = -999.0
	for p in positions:
		min_col = min(min_col, p["col"])
		max_col = max(max_col, p["col"])
		min_row = min(min_row, p["row"])
		max_row = max(max_row, p["row"])

	tile_aspect = _compute_tile_aspect()

	var content = _tile_content_frac()
	tray_tile_w = (tray_slot_size - 2.0 * TRAY_SLOT_V_MARGIN) / max(content.size.x, 0.5)
	var tray_tile_h = tray_tile_w * tile_aspect
	_fit_tray(tray_tile_w, tray_tile_h, content)

	var avail_w = board_container.size.x
	var avail_h = board_container.size.y
	var col_span = float(max_col - min_col)
	var row_span = float(max_row - min_row)

	# FIXED tile size: har level me bilkul same, kabhi chhoti/badi nahi hogi
	var eff_w = clampf(avail_w * TILE_W_FRAC, TILE_W_MIN, TILE_W_MAX)
	var eff_h = eff_w * tile_aspect

	# Normal gap (koi overlap nahi)
	var eff_sx = eff_w * SPACING_X
	var eff_sy = eff_h * SPACING_Y

	# Level width me fit nahi hota -> columns ke beech ka step kam karo (overlap)
	if col_span > 0.0 and col_span * eff_sx + eff_w > avail_w:
		eff_sx = maxf((avail_w - eff_w) / col_span, eff_w * OVERLAP_MIN_STEP)

	# Level height me fit nahi hota -> rows ke beech ka step kam karo (overlap)
	if row_span > 0.0 and row_span * eff_sy + eff_h > avail_h:
		eff_sy = maxf((avail_h - eff_h) / row_span, eff_h * OVERLAP_MIN_STEP)

	board_tile_w = eff_w
	var board_w = (max_col - min_col) * eff_sx + eff_w
	var board_h = (max_row - min_row) * eff_sy + eff_h
	var offset_x = (board_container.size.x - board_w) / 2.0 - min_col * eff_sx
	var offset_y = maxf((board_container.size.y - board_h) * 0.45, 0.0) - min_row * eff_sy

	for i in range(positions.size()):
		var p = positions[i]
		var type_idx = bag[i]
		var sym = SYMBOLS[type_idx]
		var tile = TILE_SCENE.instantiate()
		tile.box_aspect = tile_aspect
		board_container.add_child(tile)
		tile.setup(type_idx, sym["code"], sym["color"], p["layer"], p["col"], p["row"], sym.get("image", ""), GameData.get_tileset_tile_bg(GameData.selected_tileset), sym.get("image_url", ""))
		tile.set_tile_size(eff_w)
		var px = offset_x + p["col"] * eff_sx
		var py = offset_y + p["row"] * eff_sy
		tile.position = Vector2(px, py)
		tile.original_position = Vector2(px, py)
		tile.z_index = int(p["layer"] * 100 + i)
		tile.tapped.connect(_on_tile_tapped)
		tile.play_spawn(i * 0.008)
		board_tiles.append(tile)

	update_locks()
	progression_fill = 0
	level_points_earned = 0
	_last_match_time_ms = -1
	_fast_match_streak = 0
	_clear_bird()
	if is_instance_valid(praise_rect):
		praise_rect.visible = false
		praise_rect.modulate.a = 0.0
	_update_progression()
	_refresh_counters()

	_level_start_ms = Time.get_ticks_msec()
	_tap_count = 0
	Analytics.track("level_start", _ev({
		"tiles": positions.size(),
		"layers": layer_count,
		"shape": str(shape_id),
		"attempt": _fail_count + 1,
	}))

func update_locks():
	for tile in board_tiles:
		if not is_instance_valid(tile):
			continue
		var covered = false
		var has_left = false
		var has_right = false
		for other in board_tiles:
			if other == tile or not is_instance_valid(other):
				continue
			if other.layer > tile.layer:
				if abs(other.grid_col - tile.grid_col) < 1.0 and abs(other.grid_row - tile.grid_row) < 1.0:
					covered = true
			elif other.layer == tile.layer and other.z_index > tile.z_index:
				const SAME_LAYER_COVER_RANGE := 1.0
				if abs(other.grid_col - tile.grid_col) < SAME_LAYER_COVER_RANGE and abs(other.grid_row - tile.grid_row) < SAME_LAYER_COVER_RANGE:
					covered = true
			if other.layer == tile.layer and abs(other.grid_row - tile.grid_row) < 0.5:
				var col_diff = other.grid_col - tile.grid_col
				if col_diff > 0.5 and col_diff < 1.5:
					has_right = true
				elif col_diff < -0.5 and col_diff > -1.5:
					has_left = true
		tile.set_locked(covered)
	_update_hint_state()


func _refresh_counters():
	if undo_label:
		undo_label.text = str(GameData.undo_count)
	if hint_label:
		hint_label.text = str(GameData.hint_count)
	if shuffle_label:
		shuffle_label.text = str(GameData.shuffle_count)
	if coins_label:
		coins_label.text = _format_coins(GameData.coins)
	if wisdom_label:
		wisdom_label.text = _format_coins(_get_wisdom())
	_update_coin_visibility()
	_update_wisdom_visibility()


func _update_progression():
	for i in range(progression_squares.size()):
		var sq = progression_squares[i]
		var sb = sq.get_theme_stylebox("panel").duplicate()
		if i < progression_fill:
			sb.bg_color = Color(0.3, 0.9, 0.4, 0.9)
		else:
			sb.bg_color = Color(1, 1, 1, 0.25)
		sq.add_theme_stylebox_override("panel", sb)


# Common params for every gameplay event.
func _ev(extra: Dictionary = {}) -> Dictionary:
	var d = {
		"level": GameData.level,
		"mode": "daily" if GameData.is_daily_challenge else "normal",
	}
	for k in extra:
		d[k] = extra[k]
	return d


func _elapsed_sec() -> int:
	if _level_start_ms <= 0:
		return 0
	return int((Time.get_ticks_msec() - _level_start_ms) / 1000.0)


func _show_toast(msg: String):
	toast_label.text = msg
	toast_label.modulate.a = 0.0
	var t = create_tween()
	t.tween_property(toast_label, "modulate:a", 1.0, 0.15)
	t.tween_interval(1.0)
	t.tween_property(toast_label, "modulate:a", 0.0, 0.3)


# ---------------------------------------------------------------
# Core match-3 logic
# ---------------------------------------------------------------

func _on_tile_tapped(tile):
	if tile.locked or tile.in_tray:
		return
	tile.hide_hint_glow()   # <-- yeh add karo
	SoundManager.vibrate(40)
	_tap_count += 1
	if tray_order.size() >= TRAY_SIZE:
		Analytics.track("tray_full", _ev())
		_show_toast("Tray is full!")
		for t in tray_order:
			if is_instance_valid(t):
				t.play_shake()
		return

	board_tiles.erase(tile)
	tile.in_tray = true
	var g = tile.global_position
	board_container.remove_child(tile)
	tray_container.add_child(tile)
	tile.global_position = g
	tile.play_resize(tray_tile_w, TRAY_MOVE_DURATION)

	tray_history.append(tile)
	_insert_into_tray(tile)
	_relayout_tray(TRAY_MOVE_DURATION)
	get_tree().create_timer(TRAY_MOVE_DURATION).timeout.connect(func():
		SoundManager.play_block()
		_after_tray_move()
	)
	update_locks()

func _after_tray_move():
	_check_matches()

func _insert_into_tray(tile) -> void:
	var insert_at = tray_order.size()
	for i in range(tray_order.size() - 1, -1, -1):
		if is_instance_valid(tray_order[i]) and tray_order[i].tile_type == tile.tile_type:
			insert_at = i + 1
			break
	tray_order.insert(insert_at, tile)

func _relayout_tray(duration: float = TRAY_MOVE_DURATION) -> void:
	for i in range(tray_slots.size()):
		tray_slots[i] = tray_order[i] if i < tray_order.size() else null
		_set_tray_slot_filled(i, tray_slots[i] != null)
	for i in range(tray_order.size()):
		var t = tray_order[i]
		if is_instance_valid(t):
			t.z_index = 500 + i
			t.play_move_to(tray_slot_positions[i], duration)
	_update_low_space_warning()
	_update_hint_state()


func _set_tray_slot_filled(idx: int, filled: bool):
	if idx < 0 or idx >= tray_slot_panels.size():
		return
	var panel = tray_slot_panels[idx]
	if not is_instance_valid(panel):
		return
	panel.add_theme_stylebox_override("panel", panel.get_meta("sb_filled") if filled else panel.get_meta("sb_empty"))


func _check_matches():
	var counts = {}
	for t in tray_slots:
		if t != null and is_instance_valid(t):
			if not counts.has(t.tile_type):
				counts[t.tile_type] = []
			counts[t.tile_type].append(t)

	for type_idx in counts.keys():
		var group = counts[type_idx]
		if group.size() >= 3:
			var to_remove = [group[0], group[1], group[2]]
			SoundManager.play_success()
			_register_fast_match()
			for t in to_remove:
				var idx = tray_slots.find(t)
				if idx != -1:
					tray_slots[idx] = null
					_set_tray_slot_filled(idx, false)
				tray_order.erase(t)
				tray_history.erase(t)
				
				if is_instance_valid(t):
					t.play_match_pulse()
					
			_refresh_counters()
			progression_fill = min(progression_fill + 1, progression_squares.size())
			_update_progression()
			# Match removed 3 tiles - refresh the warning right away.
			_update_low_space_warning()
			_update_hint_state()

			var settle_delay = 0.22
			get_tree().create_timer(settle_delay).timeout.connect(func():
				for t in to_remove:
					if is_instance_valid(t):
						t.play_match_and_remove()
			)
			var shatter_total = settle_delay + Tile.MATCH_BURST_DURATION + Tile.MATCH_ANIM_DURATION + 0.2
			get_tree().create_timer(settle_delay + 0.05).timeout.connect(_compact_tray)
			get_tree().create_timer(shatter_total).timeout.connect(_check_win)
			get_tree().create_timer(shatter_total).timeout.connect(SoundManager.stop_success)
			return

	_check_lose()

func _register_fast_match():
	var now_ms = Time.get_ticks_msec()
	var is_fast = _last_match_time_ms != -1 and (now_ms - _last_match_time_ms) <= FAST_MATCH_MAX_GAP_MS
	_last_match_time_ms = now_ms

	if not is_fast:
		_fast_match_streak = 0
		return

	_fast_match_streak += 1

	var tier: String
	if _fast_match_streak >= 3:
		tier = "congratulation"
	elif _fast_match_streak == 2:
		tier = "amazing"
	else:
		tier = "great"
	_show_praise(tier)
	if _fast_match_streak >= BIRD_MIN_STREAK:
		_play_bird_fly_by()


# Praise (great / amazing / congratulation): plays the matching sprite
# sheet once (the Lottie already has its own pop-in + confetti), holds the
# last frame for a moment, then fades out.
func _show_praise(tier: String):
	var cfg: Dictionary = PRAISE_SHEETS.get(tier, {})
	if cfg.is_empty() or not is_instance_valid(praise_rect):
		return
	var path: String = cfg["path"]
	if not ResourceLoader.exists(path):
		push_warning("GameScreen: %s missing - praise skipped" % path)
		return
	var sheet: Texture2D = load(path)
	if sheet == null or sheet.get_width() <= 0:
		return

	_praise_token += 1
	var my_token = _praise_token
	if _praise_tween and _praise_tween.is_valid():
		_praise_tween.kill()
	if _praise_frame_tween and _praise_frame_tween.is_valid():
		_praise_frame_tween.kill()

	var frames: int = cfg["frames"]
	var cols: int = cfg["cols"]
	var rows = int(ceil(frames / float(cols)))
	var fw = float(sheet.get_width()) / cols
	var fh = float(sheet.get_height()) / rows

	var atlas = AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(0, 0, fw, fh)
	praise_rect.texture = atlas

	var max_w = min(PRAISE_MAX_W, size.x - 40.0)
	var draw_size = Vector2(max_w, max_w * fh / fw)
	praise_rect.size = draw_size
	praise_rect.pivot_offset = draw_size / 2.0
	praise_rect.scale = Vector2.ONE

	var tray_bottom = tray_container.position.y + tray_container.size.y
	praise_rect.position = Vector2((size.x - draw_size.x) / 2.0, tray_bottom + 6)

	praise_rect.visible = true
	praise_rect.modulate.a = 0.0

	SoundManager.play_praise_voice(tier)
	if tier == "congratulation":
		_play_confetti_burst()

	# Frame stepping through the sheet.
	var show_frame = func(f: float):
		var i = clampi(int(f), 0, frames - 1)
		atlas.region = Rect2((i % cols) * fw, (i / cols) * fh, fw, fh)

	var play_s: float = cfg["play_seconds"]
	_praise_frame_tween = create_tween()
	_praise_frame_tween.tween_method(show_frame, 0.0, float(frames), play_s)

	# Fade in -> play + hold last frame -> fade out.
	_praise_tween = create_tween()
	_praise_tween.tween_property(praise_rect, "modulate:a", 1.0, 0.1)
	_praise_tween.tween_interval(play_s + float(cfg["hold"]))
	_praise_tween.tween_property(praise_rect, "modulate:a", 0.0, 0.3)
	_praise_tween.tween_callback(func():
		if my_token == _praise_token and is_instance_valid(praise_rect):
			praise_rect.visible = false
	)

func _play_confetti_burst():
	var vw = size.x
	var confetti = CPUParticles2D.new()
	confetti.position = Vector2(vw / 2.0, -20)
	confetti.z_index = 4000
	confetti.one_shot = true
	confetti.amount = 60 if Tile.LOW_END else 140
	confetti.lifetime = 2.0
	confetti.explosiveness = 0.3
	confetti.direction = Vector2(0, 1)
	confetti.spread = 60
	confetti.gravity = Vector2(0, 420)
	confetti.initial_velocity_min = 160
	confetti.initial_velocity_max = 420
	confetti.angular_velocity_min = -540
	confetti.angular_velocity_max = 540
	confetti.scale_amount_min = 5
	confetti.scale_amount_max = 11
	confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	confetti.emission_rect_extents = Vector2(vw / 2.0, 4)
	confetti.color_initial_ramp = _confetti_gradient()
	overlay_layer.add_child(confetti)
	confetti.emitting = true

	get_tree().create_timer(confetti.lifetime + 0.4).timeout.connect(func():
		if is_instance_valid(confetti):
			confetti.queue_free()
	)

func _confetti_gradient() -> Gradient:
	var g = Gradient.new()
	g.colors = PackedColorArray([
		Color(0.95, 0.25, 0.3), Color(1.0, 0.8, 0.15), Color(0.3, 0.75, 0.95),
		Color(0.4, 0.85, 0.35), Color(0.95, 0.45, 0.85), Color(0.6, 0.4, 0.95),
	])
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	return g


# ---------------------------------------------------------------
# Sparrow fly-by: plays the whole newsparrow sheet once (fly in ->
# hover -> fly out), fading in/out at the ends.
# ---------------------------------------------------------------
func _play_bird_fly_by():
	if not ResourceLoader.exists(BIRD_SHEET_PATH) or not is_instance_valid(overlay_layer):
		return
	if is_instance_valid(_bird_sprite):
		return

	var tex: Texture2D = load(BIRD_SHEET_PATH)
	if tex == null:
		return

	var sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.hframes = BIRD_SHEET_COLS
	sprite.vframes = BIRD_SHEET_ROWS
	sprite.frame = 0
	var cell_w = tex.get_width() / float(BIRD_SHEET_COLS)

	var vp = get_viewport_rect().size
	var vw = size.x if size.x > 1.0 else vp.x
	var vh = size.y if size.y > 1.0 else vp.y
	var s = (vw * BIRD_WIDTH_FRAC) / cell_w
	sprite.scale = Vector2(s, s)
	sprite.position = Vector2(vw / 2.0, vh * BIRD_HEIGHT_FRAC)
	sprite.modulate.a = 0.0
	overlay_layer.add_child(sprite)
	_bird_sprite = sprite

	var play_s = BIRD_FRAME_COUNT / BIRD_FPS   # 3.24 s
	_bird_tween = create_tween()
	_bird_tween.set_parallel(true)
	_bird_tween.tween_method(_bird_step.bind(sprite), 0.0, 1.0, play_s)
	_bird_tween.tween_property(sprite, "modulate:a", 1.0, 0.15)                                   # fade in
	_bird_tween.tween_property(sprite, "modulate:a", 0.0, 0.25).set_delay(play_s - 0.25)          # fade out
	_bird_tween.chain().tween_callback(_bird_done)

func _bird_step(p: float, sprite: Sprite2D):
	if not is_instance_valid(sprite):
		return
	sprite.frame = mini(int(p * BIRD_FRAME_COUNT), BIRD_FRAME_COUNT - 1)

func _bird_done():
	if is_instance_valid(_bird_sprite):
		_bird_sprite.queue_free()
	_bird_sprite = null
	_bird_tween = null

func _clear_bird():
	if _bird_tween and _bird_tween.is_valid():
		_bird_tween.kill()
	_bird_tween = null
	if is_instance_valid(_bird_sprite):
		_bird_sprite.queue_free()
	_bird_sprite = null

func _compact_tray():
	var remaining = []
	for t in tray_slots:
		if t != null and is_instance_valid(t):
			remaining.append(t)
	for i in range(tray_slots.size()):
		tray_slots[i] = null
	for i in range(remaining.size()):
		tray_slots[i] = remaining[i]
		remaining[i].play_move_to(tray_slot_positions[i], 0.25)
	for i in range(tray_slots.size()):
		_set_tray_slot_filled(i, tray_slots[i] != null)
	_update_low_space_warning()
	_update_hint_state()


func _check_win():
	if board_tiles.is_empty():
		var tray_empty = true
		for t in tray_slots:
			if t != null:
				tray_empty = false
				break
		if tray_empty:
			if GameData.is_daily_challenge:
				_show_daily_challenge_complete()
			else:
				_show_level_complete()
			return
	_check_lose()

func _check_lose():
	var full = true
	for t in tray_slots:
		if t == null:
			full = false
			break
	if full:
		var counts = {}
		for t in tray_slots:
			if not counts.has(t.tile_type):
				counts[t.tile_type] = 0
			counts[t.tile_type] += 1
		var can_match = false
		for k in counts.keys():
			if counts[k] >= 3:
				can_match = true
		if not can_match:
			_show_game_over()

# ---------------------------------------------------------------
# Powerup buttons
# ---------------------------------------------------------------

func _is_power_unlocked(unlock_level: int) -> bool:
	if GameData.is_daily_challenge:
		return true
	return GameData.level >= unlock_level


func _apply_power_lock(btn: Button, badge_label: Label, unlock_level: int):
	if _is_power_unlocked(unlock_level):
		return
	btn.modulate = Color(1, 1, 1, 0.5)
	if badge_label and is_instance_valid(badge_label.get_parent()):
		badge_label.get_parent().visible = false

	var lock_lbl = Label.new()
	lock_lbl.text = "🔒"
	lock_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock_lbl.add_theme_font_size_override("font_size", int(btn.size.x * 0.34))
	lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(lock_lbl)

	var caption = Label.new()
	caption.text = "LVL %d" % unlock_level
	caption.position = Vector2(-14, btn.size.y + 4)
	caption.size = Vector2(btn.size.x + 28, 24)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 15)
	caption.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.4))
	caption.add_theme_constant_override("outline_size", 3)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(caption)

# ---------------------------------------------------------------
# Powerup "out of free uses" flow.
# When a player's free back/magic(hint)/shuffle count hits 0, they can
# get ONE more use by either:
#   1) spending POWERUP_COST_COINS coins (if they have enough), or
#   2) watching a rewarded ad - gated per-powerup by RemoteConfig's
#      xxx_reward_flag, using xxx_reward_id as the ad unit (see
#      AdManager.show_rewarded). If that flag is 0 (ads off) and they
#      don't have enough coins, they're simply out.
# `grant` is only called once a use has actually been earned; each
# _on_xxx_pressed() below passes a grant callback that bumps its own
# GameData counter by 1 and re-runs itself so the normal path plays out.
# ---------------------------------------------------------------
const POWERUP_COST_COINS := 100
const HINT_GLOW_TIME := 0.9   # tiles kitni der chamkengi, phir tray me jayengi

func _earn_more_powerup_uses(reward_flag_key: String, reward_id_key: String, grant: Callable) -> void:
	if GameData.coins >= POWERUP_COST_COINS:
		Analytics.track("powerup_earn", _ev({"powerup": reward_flag_key, "method": "coins"}))
		GameData.coins -= POWERUP_COST_COINS
		GameData.save_game()
		_refresh_counters()
		grant.call()
		return
	if RemoteConfig.get_flag(reward_flag_key):
		var ad_id := RemoteConfig.get_id(reward_id_key)
		_show_toast("Watch an ad for one more...")
		Analytics.track("powerup_earn", _ev({"powerup": reward_flag_key, "method": "ad_request"}))
		AdManager.show_rewarded(ad_id, func(earned):
			if earned:
				Analytics.track("powerup_earn", _ev({"powerup": reward_flag_key, "method": "ad_earned"}))
				grant.call()
			else:
				_show_toast("Watch the full ad to earn one more use")
		)
	else:
		Analytics.track("powerup_earn", _ev({"powerup": reward_flag_key, "method": "not_available"}))
		_show_toast("Not enough coins!")


func _on_undo_pressed():
	if not _is_power_unlocked(UNDO_UNLOCK_LEVEL):
		_show_toast("Unlocks at Level %d" % UNDO_UNLOCK_LEVEL)
		return
	if GameData.undo_count <= 0:
		_earn_more_powerup_uses("back_reward_flag", "back_reward_id", func():
			GameData.undo_count += 1
			_refresh_counters()
			_on_undo_pressed()
		)
		return
	if tray_history.is_empty():
		_show_toast("Nothing to undo")
		return
		
	var tile = tray_history.pop_back()
	tray_order.erase(tile)
	tile.in_tray = false
	var g = tile.global_position
	tray_container.remove_child(tile)
	board_container.add_child(tile)
	tile.global_position = g
	tile.rotation_degrees = 0
	tile.modulate.a = 1.0
	tile.play_resize(board_tile_w, 0.3)
	tile.play_move_to(tile.original_position, 0.3)
	board_tiles.append(tile)

	_relayout_tray()
	GameData.undo_count -= 1
	Analytics.track("powerup_use", _ev({"powerup": "undo"}))
	_refresh_counters()
	update_locks()


# Returns the tiles to tap for a hint (empty array = no hint possible).
# Counts tiles already in the tray + free tiles on the board, and picks
# the type that needs the fewest taps.
func _find_hint_tiles() -> Array:
	var free_slots = TRAY_SIZE - tray_order.size()
	if free_slots <= 0:
		return []
	var tray_counts = {}
	for t in tray_order:
		if is_instance_valid(t):
			tray_counts[t.tile_type] = int(tray_counts.get(t.tile_type, 0)) + 1
	var by_type = {}
	for t in board_tiles:
		if is_instance_valid(t) and not t.locked and not t.in_tray:
			if not by_type.has(t.tile_type):
				by_type[t.tile_type] = []
			by_type[t.tile_type].append(t)
	var best: Array = []
	for k in by_type.keys():
		var need = 3 - int(tray_counts.get(k, 0))
		if need <= 0 or need > by_type[k].size() or need > free_slots:
			continue
		if best.is_empty() or need < best.size():
			best = by_type[k].slice(0, need)
	return best


# Greys out / disables the hint button when no hint is possible.
func _update_hint_state():
	if not is_instance_valid(hint_btn_node):
		return
	if not _is_power_unlocked(HINT_UNLOCK_LEVEL):
		return   # level-lock visuals handled by _apply_power_lock
	var available = not _hint_busy and not _find_hint_tiles().is_empty()
	# NOT using .disabled: a disabled Button can lose its image. Instead the
	# button stays fully visible, just greyed out and ignoring touches.
	hint_btn_node.mouse_filter = Control.MOUSE_FILTER_STOP if available else Control.MOUSE_FILTER_IGNORE
	hint_btn_node.modulate = Color(1, 1, 1, 1.0) if available else Color(0.5, 0.5, 0.5, 1.0)


func _on_hint_pressed():
	if not _is_power_unlocked(HINT_UNLOCK_LEVEL):
		_show_toast("Unlocks at Level %d" % HINT_UNLOCK_LEVEL)
		return
	if _hint_busy:
		return
	# Check availability FIRST so coins / ads are never spent for nothing.
	var found = _find_hint_tiles()
	if found.is_empty():
		_update_hint_state()
		return
	if GameData.hint_count <= 0:
		_earn_more_powerup_uses("magic_reward_flag", "magic_reward_id", func():
			GameData.hint_count += 1
			_refresh_counters()
			_on_hint_pressed()
		)
		return
	GameData.hint_count -= 1
	Analytics.track("powerup_use", _ev({"powerup": "hint"}))
	_refresh_counters()
	_hint_busy = true
	_update_hint_state()

	# 1) Pehle tiles ko highlight karo
	for t in found:
		if is_instance_valid(t):
			t.show_hint_glow()
	await get_tree().create_timer(HINT_GLOW_TIME).timeout
	if not is_inside_tree():
		return

	# 2) Phir ek ek karke tray me bhejo
	for i in range(found.size()):
		var t = found[i]
		get_tree().create_timer(i * 0.18).timeout.connect(func():
			if is_instance_valid(t):
				_on_tile_tapped(t)
		)
	get_tree().create_timer(found.size() * 0.18 + 0.1).timeout.connect(func():
		_hint_busy = false
		_update_hint_state()
	)

func _on_shuffle_pressed():
	if not _is_power_unlocked(SHUFFLE_UNLOCK_LEVEL):
		_show_toast("Unlocks at Level %d" % SHUFFLE_UNLOCK_LEVEL)
		return
	if GameData.shuffle_count <= 0:
		_earn_more_powerup_uses("shuffle_reward_flag", "shuffle_reward_id", func():
			GameData.shuffle_count += 1
			_refresh_counters()
			_on_shuffle_pressed()
		)
		return
	if board_tiles.size() < 2:
		return
	var types = []
	for t in board_tiles:
		types.append(t.tile_type)
	types.shuffle()
	for i in range(board_tiles.size()):
		var tile = board_tiles[i]
		var new_type = types[i]
		var sym = SYMBOLS[new_type]
		tile.play_shuffle_flip(new_type, sym["code"], sym["color"], sym.get("image", ""), sym.get("image_url", ""))
	GameData.shuffle_count -= 1
	Analytics.track("powerup_use", _ev({"powerup": "shuffle"}))
	_refresh_counters()
	_update_hint_state()
	_show_toast("Shuffled!")


# ---------------------------------------------------------------
# Win / lose popups
# ---------------------------------------------------------------

var _lc_done := false
const WISDOM_PER_COMPLETE := 5   # level / daily challenge complete hone par kitna wisdom
var _wisdom_awarded := false     # ek hi baar dene ke liye

func _award_complete_wisdom() -> void:
	if _wisdom_awarded:
		return
	_wisdom_awarded = true
	GameData.award_wisdom(WISDOM_PER_COMPLETE)
	level_points_earned += WISDOM_PER_COMPLETE
	GameData.save_game()
	_refresh_counters()
	
func _show_level_complete():
	if _lc_done:
		return
	_lc_done = true
	Analytics.track("level_complete", _ev({
		"seconds": _elapsed_sec(),
		"taps": _tap_count,
		"fails": _fail_count,
	}))
	_award_complete_wisdom()          # <-- yeh add kiya
	_advance_after_level_complete()
	await get_tree().create_timer(0.35).timeout
	GameData.goto_scene("res://scenes/LevelCompleteScreen.tscn")

func _advance_after_level_complete():
	var completed_before = GameData.get_levels_completed()
	
	var first_clear = GameData.level >= GameData.max_level
	GameData.pending_level_coins = 0
	GameData.pending_reward_popup = false
	if first_clear or GameData.REWARD_ON_REPLAY:
		GameData.coins += GameData.LEVEL_CLEAR_COINS
		GameData.pending_level_coins = GameData.LEVEL_CLEAR_COINS
		GameData.pending_reward_popup = GameData.register_reward_progress("level")
	GameData.level += 1
	
	if GameData.level > GameData.max_level:
		GameData.max_level = GameData.level
	GameData.games_played += 1
	GameData.save_game()
	GameData.check_crown_unlock(completed_before, GameData.get_levels_completed())

const CHAPTER_GIFT_COINS := 20
const RewardPopupScript = preload("res://scripts/RewardPopup.gd")

func _award_chapter_gift(gift_lbl: Control):
	GameData.coins += CHAPTER_GIFT_COINS
	GameData.save_game()
	_refresh_counters()
	if gift_lbl != null and is_instance_valid(gift_lbl):
		var t = create_tween()
		t.tween_property(gift_lbl, "scale", Vector2(1.3, 1.3), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(gift_lbl, "scale", Vector2.ONE, 0.18)
	SoundManager.play_success()
	_show_toast("Gift opened! +%d Coins" % CHAPTER_GIFT_COINS)


# ---------------------------------------------------------------
# Daily challenge complete screen: dark dim + "off to a Win!" text +
# images/appopen/dailychallenge.png (mascot + ribbon) + "Tap to continue".
# Tap anywhere -> back to the Daily Challenge calendar.
# ---------------------------------------------------------------
const DAILY_WIN_IMG := "res://images/appopen/dailychallenge.png"
const DAILY_WIN_FONT_PATHS := [
	"res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf",
	"res://fonts/Baloo_Bhai_2/BalooBhai2-Bold.ttf",
]
const DAILY_WIN_TEXT := "off to a Win!"
const DAILY_WIN_TEXT_COLOR := Color("#FED74B")      # text fill
const DAILY_WIN_OUTLINE_COLOR := Color("#B92B00")   # text border
const DAILY_WIN_IMG_WIDTH_FRAC := 0.86              # image width as a fraction of screen width
const DAILY_WIN_CENTER_Y_FRAC := 0.52               # image centre, 0 = top, 1 = bottom
const DAILY_WIN_DIM_ALPHA := 0.75
const DAILY_WIN_TAP_Y_FRAC := 0.82   # "Tap to continue" ka vertical center (screen height ka hissa). Neeche banner ad ke upar rakhne ke liye; kam = aur upar

var _daily_win_done := false


func _load_daily_win_font() -> Font:
	for p in DAILY_WIN_FONT_PATHS:
		if ResourceLoader.exists(p):
			return load(p)
	return null


const DAILY_WIN_ARC_RADIUS_FRAC := 1.2   # arc radius as a fraction of screen width: smaller = more curved, bigger = flatter


# Text bent along an arch (middle highest, ends lower), like a rainbow.
# One Label per letter, each rotated to follow the curve. The outline is
# drawn as a separate layer UNDER all the letters so a letter's border never
# covers its neighbour's fill. Returns a Control whose (0,0) is the middle of
# the text at the top of the arch - position it where the text should sit.
func _make_arc_text(text: String, font: Font, fs: int, fill: Color, outline: Color, outline_px: int, radius: float, spacing: float = 0.0) -> Control:
	var f: Font = font if font != null else ThemeDB.fallback_font
	var root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var advances: Array = []
	var total := 0.0
	for i in range(text.length()):
		var cw = f.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		advances.append(cw)
		total += cw + spacing
	total -= spacing
	var line_h = f.get_height(fs)

	for layer in range(2):   # 0 = outline layer, 1 = fill layer
		var cursor = -total / 2.0
		for i in range(text.length()):
			var cw: float = advances[i]
			var s = cursor + cw / 2.0   # distance of this letter's centre from the middle, along the text
			cursor += cw + spacing
			if text[i] == " ":
				continue
			var ang = s / radius
			var p = Vector2(radius * sin(ang), radius * (1.0 - cos(ang)))
			var lbl = Label.new()
			lbl.text = text[i]
			lbl.size = Vector2(cw, line_h)
			lbl.position = p - lbl.size / 2.0
			lbl.pivot_offset = lbl.size / 2.0
			lbl.rotation = ang
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if font:
				lbl.add_theme_font_override("font", font)
			lbl.add_theme_font_size_override("font_size", fs)
			if layer == 0:
				lbl.add_theme_color_override("font_color", outline)
				lbl.add_theme_color_override("font_outline_color", outline)
				lbl.add_theme_constant_override("outline_size", outline_px)
			else:
				lbl.add_theme_color_override("font_color", fill)
				lbl.add_theme_constant_override("outline_size", 0)
			root.add_child(lbl)
	return root

var _month_award_pending := false
var _award_month := 0
var _award_year := 0

func _days_in_month(year: int, month: int) -> int:
	var ny = year
	var nm = month + 1
	if nm > 12:
		nm = 1
		ny += 1
	var a = Time.get_unix_time_from_datetime_string("%04d-%02d-01 00:00:00" % [ny, nm])
	var b = Time.get_unix_time_from_datetime_string("%04d-%02d-01 00:00:00" % [year, month])
	return int(round((a - b) / 86400.0))

func _month_completed_by(date_str: String) -> bool:
	var parts = date_str.split("-")
	if parts.size() < 3:
		return false
	var y = int(parts[0])
	var m = int(parts[1])
	var done: Array = GameData.get_completed_dates_for_month(y, m)
	for d in range(1, _days_in_month(y, m) + 1):
		var ds = "%04d-%02d-%02d" % [y, m, d]
		if ds == date_str:
			continue
		if not done.has(ds):
			return false
	return true
	
# Is date ko complete karne ke baad poora mahina complete hua? (aur award pehle unlock nahi tha)
func _check_month_award(date_str: String) -> void:
	_month_award_pending = false
	var parts = date_str.split("-")
	if parts.size() < 3:
		return
	var y = int(parts[0])
	var m = int(parts[1])
	var done: Array = GameData.get_completed_dates_for_month(y, m)
	for d in range(1, _days_in_month(y, m) + 1):
		if not done.has("%04d-%02d-%02d" % [y, m, d]):
			return
	if GameData.is_month_award_unlocked(y, m):
		return
	_award_year = y
	_award_month = m
	_month_award_pending = true
	Analytics.track("daily_month_award_shown", {"month": m, "year": y})

func _go_to_daily_calendar() -> void:
	GameData.is_daily_challenge = false
	GameData.goto_scene("res://scenes/DailyChallengeCalendarScreen.tscn")

func _show_daily_challenge_complete():
	# Date save hone SE PEHLE check karo ki yeh mahina poora karegi ya nahi
	var finishing_month := _month_completed_by(GameData.daily_challenge_date)

	GameData.complete_daily_challenge_local(GameData.daily_challenge_date)
	_award_complete_wisdom()
	Analytics.track("daily_challenge_complete", _ev({"seconds": _elapsed_sec(), "taps": _tap_count}))

	_month_award_pending = finishing_month
	if finishing_month:
		var p = GameData.daily_challenge_date.split("-")
		_award_year = int(p[0])
		_award_month = int(p[1])
		Analytics.track("daily_month_award_shown", {"month": _award_month, "year": _award_year})
	print("MONTH AWARD pending = ", _month_award_pending, " date = ", GameData.daily_challenge_date)
	
	var vp = get_viewport_rect().size
	var vw = size.x if size.x > 1.0 else vp.x
	var vh = size.y if size.y > 1.0 else vp.y
	var font: Font = _load_daily_win_font()

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, DAILY_WIN_DIM_ALPHA)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.modulate.a = 0.0
	overlay_layer.add_child(dim)
	dim.create_tween().tween_property(dim, "modulate:a", 1.0, 0.25)

	# ---------- Mascot + ribbon image ----------
	var img_w = vw * DAILY_WIN_IMG_WIDTH_FRAC
	var img_h = img_w
	var art: TextureRect = null
	if ResourceLoader.exists(DAILY_WIN_IMG):
		var tex: Texture2D = load(DAILY_WIN_IMG)
		if tex != null and tex.get_width() > 0:
			img_h = img_w * float(tex.get_height()) / float(tex.get_width())
		art = TextureRect.new()
		art.texture = tex
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.size = Vector2(img_w, img_h)
		art.position = Vector2((vw - img_w) / 2.0, vh * DAILY_WIN_CENTER_Y_FRAC - img_h / 2.0)
		art.pivot_offset = Vector2(img_w / 2.0, img_h / 2.0)
		art.scale = Vector2(0.6, 0.6)
		dim.add_child(art)
		art.create_tween().tween_property(art, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var img_top = vh * DAILY_WIN_CENTER_Y_FRAC - img_h / 2.0

	# ---------- "off to a Win!" ----------
	var title_fs = int(vw * 0.10)
	var title = _make_arc_text(
		DAILY_WIN_TEXT, font, title_fs,
		DAILY_WIN_TEXT_COLOR, DAILY_WIN_OUTLINE_COLOR,
		maxi(6, int(vw * 0.022)), vw * DAILY_WIN_ARC_RADIUS_FRAC)
	# (0,0) of the arc = middle of the text, at its highest point.
	title.position = Vector2(vw / 2.0, img_top - title_fs * 0.65)
	dim.add_child(title)

	# ---------- "Tap to continue" ----------
	var tap_fs = int(vw * 0.045)
	var tap_lbl = Label.new()
	tap_lbl.text = "Tap to continue"
	tap_lbl.position = Vector2(0, vh * DAILY_WIN_TAP_Y_FRAC - tap_fs * 0.8)
	tap_lbl.size = Vector2(vw, tap_fs * 1.6)
	tap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		tap_lbl.add_theme_font_override("font", font)
	tap_lbl.add_theme_font_size_override("font_size", tap_fs)
	tap_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	tap_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	tap_lbl.add_theme_constant_override("outline_size", 4)
	dim.add_child(tap_lbl)
	var pulse = tap_lbl.create_tween().set_loops()
	pulse.tween_property(tap_lbl, "modulate:a", 0.45, 0.8)
	pulse.tween_property(tap_lbl, "modulate:a", 1.0, 0.8)

	# ---------- Tap anywhere to continue ----------
		# ---------- Tap anywhere to continue ----------
	var tap_btn = Button.new()
	tap_btn.flat = true
	tap_btn.focus_mode = Control.FOCUS_NONE
	tap_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(tap_btn)
	tap_btn.pressed.connect(func():
		if _daily_win_done:
			return
		_daily_win_done = true
		if _month_award_pending:
			GameData.set_meta("celebrate_month", Vector2i(_award_year, _award_month))
		_go_to_daily_calendar()
	)

# ---------- "No more moves" popup art (res://images/backgrounds/) ----------
const GO_HEADER_IMG := "res://images/backgrounds/nomoremove.png"    # 1176x480 header
const GO_CAT_IMG := "res://images/backgrounds/cat.png"              # 944x832 crying cat
const GO_RAYS_IMG := "res://images/backgrounds/Vector.png"          # 1152x1016 sunburst (capital V!)
const GO_BTN_BLUE_IMG := "res://images/backgrounds/retry.png"       # 572x220 blue pill (Home / Replay)
const GO_BTN_GREEN_IMG := "res://images/backgrounds/changes.png"    # 1304x432 green pill + clapper icon
const GO_CLOSE_IMG := "res://images/backgrounds/close.png"
# Icons on the blue buttons:
const GO_HOME_ICON := "res://images/gift/home.png"
const GO_REPLAY_ICON := "res://images/gift/replay.png"

const GO_PANEL_BG := Color("#FBEBD1")
const GO_PANEL_BORDER := Color("#FFF8EA")
const GO_BLUE_OUTLINE := Color("#0B2C8F")     # Home / Replay text outline
const GO_GREEN_OUTLINE := Color("#1E6B12")    # One more chance text outline
const GO_HEADER_W_FRAC := 0.9                 # header width / popup width (chhota karna ho to kam karo)
const GO_POPUP_MAX_W := 640.0                 # popup ki max width (bada karna ho to badhao)
const GO_SIDE_MARGIN := 36.0                  # screen ke left/right ka kam se kam gap
const GO_RAYS_ALPHA := 0.28                   # cat ke peeche sunburst ki taqat (0 = hide)


func _go_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null


func _go_label(text: String, rect: Rect2, font: Font, fs: int, outline: Color, outline_px: int) -> Label:
	var l = Label.new()
	l.text = text
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", outline_px)
	return l


# Button drawn as one image; falls back to a flat pill if the image is missing.
func _go_image_button(path: String, pos: Vector2, sz: Vector2, fb_color: Color) -> BaseButton:
	var tex = _go_tex(path)
	var b: BaseButton
	if tex != null:
		var tb = TextureButton.new()
		tb.ignore_texture_size = true
		tb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		tb.texture_normal = tex
		b = tb
	else:
		var fb = Button.new()
		var sbx = StyleBoxFlat.new()
		sbx.bg_color = fb_color
		sbx.set_corner_radius_all(int(sz.y / 2.0))
		for state in ["normal", "hover", "pressed", "focus"]:
			fb.add_theme_stylebox_override(state, sbx)
		b = fb
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = sz
	return b


# Blue pill (retry.png) with optional icon on the left + white text.
func _go_blue_button(parent: Control, text: String, icon_path: String, pos: Vector2, sz: Vector2, font: Font, fs: int) -> BaseButton:
	var b = _go_image_button(GO_BTN_BLUE_IMG, pos, sz, Color(0.1, 0.35, 0.85))
	parent.add_child(b)
	var icon_tex = _go_tex(icon_path)
	var text_x = 0.0
	var text_w = sz.x
	if icon_tex != null:
		var isz = sz.y * 0.52
		var ic = TextureRect.new()
		ic.texture = icon_tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.size = Vector2(isz, isz)
		ic.position = Vector2(sz.x * 0.15, (sz.y - isz) / 2.0 - sz.y * 0.03)
		b.add_child(ic)
		text_x = sz.x * 0.30
		text_w = sz.x * 0.65
	b.add_child(_go_label(text, Rect2(text_x, -sz.y * 0.03, text_w, sz.y), font, fs, GO_BLUE_OUTLINE, maxi(2, int(fs * 0.18))))
	return b


func _show_game_over():
	_fail_count += 1
	Analytics.track("level_fail", _ev({"seconds": _elapsed_sec(), "taps": _tap_count, "fails": _fail_count}))
	var vw = size.x
	var vh = size.y
	var font: Font = _load_daily_win_font()   # Baloo Bhai 2 Bold

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_layer.add_child(dim)

	# ---------- sizes (sab popup width `pw` se nikalte hain) ----------
	var pw = minf(vw - GO_SIDE_MARGIN * 2.0, GO_POPUP_MAX_W)

	var header_tex = _go_tex(GO_HEADER_IMG)
	var header_w = pw * GO_HEADER_W_FRAC
	var header_h = header_w * 480.0 / 1176.0
	if header_tex != null and header_tex.get_width() > 0:
		header_h = header_w * float(header_tex.get_height()) / float(header_tex.get_width())
	var header_up = header_h * 0.68                   # header ka kitna hissa popup ke UPAR
	var top_gap = (header_h - header_up) + pw * 0.015  # header ke neeche ka gap

	var cat_slot_h = pw * 0.40
	var y_cat = top_gap
	var cat_cy = y_cat + cat_slot_h * 0.55

	var btn_w = pw * 0.40
	var btn_h = btn_w * 220.0 / 572.0
	var btn_gap = pw * 0.035
	var y_row = y_cat + cat_slot_h + pw * 0.02

	var cta_w = pw * 0.92
	var cta_h = cta_w * 432.0 / 1304.0               # changes.png has glow padding around the pill
	var y_cta = y_row + btn_h + pw * 0.015 - cta_h * 0.15
	var panel_h = y_cta + cta_h * 0.89 + pw * 0.045

	# chhoti screen par poora fit ho
	var total_h = panel_h + header_up
	var fit = minf(1.0, (vh - 40.0) / total_h)
	var center_y = (panel_h - header_up) / 2.0

	# ---------- panel ----------
	var panel = Panel.new()
	panel.size = Vector2(pw, panel_h)
	panel.position = Vector2((vw - pw) / 2.0, vh / 2.0 - center_y)
	panel.pivot_offset = Vector2(pw / 2.0, center_y)
	var sb = StyleBoxFlat.new()
	sb.bg_color = GO_PANEL_BG
	sb.set_corner_radius_all(int(pw * 0.08))
	sb.set_border_width_all(5)
	sb.border_color = GO_PANEL_BORDER
	panel.add_theme_stylebox_override("panel", sb)
	panel.clip_contents = false
	panel.scale = Vector2(fit * 0.7, fit * 0.7)
	dim.add_child(panel)

	# ---------- sunburst behind the cat (clipped to the popup) ----------
	var rays_tex = _go_tex(GO_RAYS_IMG)
	if rays_tex != null and GO_RAYS_ALPHA > 0.0:
		var rays_clip = Control.new()
		rays_clip.position = Vector2.ZERO
		rays_clip.size = Vector2(pw, panel_h)
		rays_clip.clip_contents = true
		rays_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(rays_clip)
		var rays_w = pw * 0.95
		var rays_h = rays_w * 1016.0 / 1152.0
		var rays = TextureRect.new()
		rays.texture = rays_tex
		rays.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rays.stretch_mode = TextureRect.STRETCH_SCALE
		rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rays.size = Vector2(rays_w, rays_h)
		# burst ka center image me (0.5, 0.433) pe hai -> cat ke center pe laao
		rays.position = Vector2((pw - rays_w) / 2.0, cat_cy - rays_h * 0.433)
		rays.modulate = Color(1, 1, 1, GO_RAYS_ALPHA)
		rays_clip.add_child(rays)

	# ---------- cat ----------
	var cat_tex = _go_tex(GO_CAT_IMG)
	if cat_tex != null:
		var cat_w = pw * 0.60
		var cat_h = cat_w * float(cat_tex.get_height()) / maxf(float(cat_tex.get_width()), 1.0)
		var cat = TextureRect.new()
		cat.texture = cat_tex
		cat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cat.size = Vector2(cat_w, cat_h)
		cat.position = Vector2((pw - cat_w) / 2.0, cat_cy - cat_h / 2.0)
		panel.add_child(cat)

	# ---------- HOME / REPLAY ----------
	var row_w = btn_w * 2.0 + btn_gap
	var row_x = (pw - row_w) / 2.0
	var btn_fs = int(pw * 0.062)

	var home_btn = _go_blue_button(panel, "Home", GO_HOME_ICON, Vector2(row_x, y_row), Vector2(btn_w, btn_h), font, btn_fs)
	UiKit.add_press_bounce(home_btn, 0.96)
	# FIX: reset the daily-challenge flag when going HOME from game over too.
	home_btn.pressed.connect(func():
		Analytics.track("game_over_home_click", _ev())
		GameData.is_daily_challenge = false
		GameData.goto_scene("res://scenes/MainMenu.tscn")
	)

	var replay_btn = _go_blue_button(panel, "Replay", GO_REPLAY_ICON, Vector2(row_x + btn_w + btn_gap, y_row), Vector2(btn_w, btn_h), font, btn_fs)
	UiKit.add_press_bounce(replay_btn, 0.96)
	replay_btn.pressed.connect(func():
		Analytics.track("game_over_replay_click", _ev())
		dim.queue_free()
		generate_level()
	)

	# ---------- ONE MORE CHANCE (changes.png) ----------
	var cta = _go_image_button(GO_BTN_GREEN_IMG, Vector2((pw - cta_w) / 2.0, y_cta), Vector2(cta_w, cta_h), Color(0.25, 0.8, 0.4))
	panel.add_child(cta)
	UiKit.add_press_bounce(cta, 0.97)
	# clapper icon image ke left me baked hai -> text right wale hisse me center
	var cta_text_x = cta_w * 0.28
	var cta_text_w = cta_w * 0.67
	cta.add_child(_go_label("One more chance", Rect2(cta_text_x, cta_h * 0.26, cta_text_w, cta_h * 0.30), font, int(pw * 0.070), GO_GREEN_OUTLINE, maxi(3, int(pw * 0.011))))
	cta.add_child(_go_label("Watch an Ad", Rect2(cta_text_x, cta_h * 0.54, cta_text_w, cta_h * 0.22), font, int(pw * 0.043), GO_GREEN_OUTLINE, maxi(2, int(pw * 0.006))))
	cta.pressed.connect(func():
		Analytics.track("game_over_continue_click", _ev())
		dim.queue_free()
		if RemoteConfig.get_flag("challenge_reward_flag"):
			AdManager.show_rewarded(RemoteConfig.get_id("challenge_reward_id"), func(earned):
				if earned:
					_continue_from_game_over()
				else:
					_show_toast("Watch the full ad to get one more chance")
			)
		else:
			_continue_from_game_over()
	)

	# ---------- header (nomoremove.png) - popup ke upar ----------
	if header_tex != null:
		var header = TextureRect.new()
		header.texture = header_tex
		header.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		header.stretch_mode = TextureRect.STRETCH_SCALE
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.size = Vector2(header_w, header_h)
		header.position = Vector2((pw - header_w) / 2.0, -header_up)
		panel.add_child(header)
	else:
		panel.add_child(_go_label("NO MORE MOVES", Rect2(0, -header_up * 0.5, pw, header_h * 0.5), font, int(pw * 0.07), GO_BLUE_OUTLINE, 6))

	# ---------- close (X): sirf popup band karta hai ----------
	var x_sz = pw * 0.12
	var x_btn = _go_image_button(GO_CLOSE_IMG, Vector2(pw - x_sz * 0.78, -x_sz * 0.15), Vector2(x_sz, x_sz), Color(0.9, 0.25, 0.23))
	panel.add_child(x_btn)
	UiKit.add_press_bounce(x_btn, 0.92)
	x_btn.pressed.connect(func():
		Analytics.track("game_over_close_click", _ev())
		dim.queue_free()
	)

	# ---------- pop-in ----------
	var t = create_tween()
	t.tween_property(panel, "scale", Vector2(fit, fit), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _continue_from_game_over():
	Analytics.track("game_over_continue_used", _ev())
	for tile in tray_order.duplicate():
		if not is_instance_valid(tile):
			continue
		var idx = tray_slots.find(tile)
		if idx != -1:
			tray_slots[idx] = null
			_set_tray_slot_filled(idx, false)
		tile.in_tray = false
		var g = tile.global_position
		tray_container.remove_child(tile)
		board_container.add_child(tile)
		tile.global_position = g
		tile.rotation_degrees = 0
		tile.modulate.a = 1.0
		tile.play_resize(board_tile_w, 0.3)
		tile.play_move_to(tile.original_position, 0.3)
		board_tiles.append(tile)
	tray_order.clear()
	tray_history.clear()
	update_locks()
	_update_low_space_warning()


func _make_result_panel(title_txt: String, sub_txt: String, action_txt: String, accent: Color) -> Panel:
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_layer.add_child(dim)

	var panel = Panel.new()
	panel.size = Vector2(500, 320)
	panel.position = Vector2((size.x - 500) / 2.0, (size.y - 320) / 2.0)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1)
	sb.set_corner_radius_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	panel.scale = Vector2(0.7, 0.7)
	panel.pivot_offset = panel.size / 2

	dim.add_child(panel)

	var title_lbl = Label.new()
	title_lbl.text = title_txt
	title_lbl.position = Vector2(0, 40)
	title_lbl.size = Vector2(500, 40)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 28)
	title_lbl.add_theme_color_override("font_color", accent)
	# White card: thin darker outline only (global theme's thick dark
	# outline smeared the text).
	title_lbl.add_theme_color_override("font_outline_color", Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 1.0))
	title_lbl.add_theme_constant_override("outline_size", 2)
	panel.add_child(title_lbl)

	var sub_lbl = Label.new()
	sub_lbl.text = sub_txt
	sub_lbl.position = Vector2(20, 100)
	sub_lbl.size = Vector2(460, 60)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	sub_lbl.add_theme_font_size_override("font_size", 18)
	sub_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
	sub_lbl.add_theme_constant_override("outline_size", 0)
	panel.add_child(sub_lbl)

	var btn = Button.new()
	btn.text = action_txt
	btn.position = Vector2(140, 220)
	btn.size = Vector2(220, 60)
	var bsb = StyleBoxFlat.new()
	bsb.bg_color = accent
	bsb.set_corner_radius_all(30)
	for state in ["normal", "hover", "pressed", "focus"]:
		btn.add_theme_stylebox_override(state, bsb)
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	btn.add_theme_font_size_override("font_size", 20)
	panel.add_child(btn)
	panel.set_meta("action_btn", btn)

	var t = create_tween()
	t.tween_property(panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	return panel
