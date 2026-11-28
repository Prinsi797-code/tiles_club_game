extends Control
# "Worlds" progress map, opened from the "..." (3-dot) button on the
# Main Menu. Unlike the old flat 18-chapter list, levels are now
# grouped into named worlds (see GameData.WORLDS: The Start, Rise,
# United States, Japan, ...) and each world is split into its own
# small chapters (background cards) - a new background every 4 levels
# in The Start, every 8 in Rise, every 10 in United States/Japan.
#
# - Worlds not reached yet are shown fully locked.
# - Inside an unlocked world, chapters already reached show their real
#   background image (res://images/backgrounds/bg1.png, bg2.png, ...,
#   numbered in world/chapter order - see GameData.get_flat_chapter_index).
#   Chapters not reached yet stay locked.
# - Tapping an unlocked level tile starts that level directly.
#
# ROW LAYOUT (changed): each chapter row is
#       [ FIXED chapter-number box ] [ scrollable level boxes ... ]
# The first box (chapter number 1, 2, 3 ...) never scrolls, so while
# swiping left <-> right you always see which chapter the levels belong to.

# Level boxes (one row per chapter, see _make_chapter_row)
# Tile size is NOT fixed: it is computed in _build_ui from the real screen
# width so it scales on iPhone / iPad / any size (see _calc_box_size).
const ROW_PAD = 8.0             # left/right padding inside each white row
const LIST_MAX_W = 900.0        # widest the white rows may get (iPad)
const MIN_BOX = 44.0
const MAX_BOX = 130.0
const VISIBLE_TILES = 6.5       # how many tiles fit on screen per row (smaller = BIGGER tiles).
								# Rows with more tiles scroll left <-> right.
const SCROLL_PAD = 8.0          # space inside the row's scroll area so tile glow/dot isn't clipped
const BOTTOM_EXTRA = 0.15       # extra space under the tiles (x tile size) so the bottom border/shadow is not cut
var _box := 72.0                # current tile size (set in _build_ui)
var _gap := 8.0                 # gap between tiles (set in _build_ui)
const IMG_UNLOCKED = "res://images/backgrounds/bg.png"      # green box
const IMG_OPENED = "res://images/backgrounds/unlock.png"       # background of this whole page
const IMG_LOCKED = "res://images/backgrounds/lock.png"      # grey lock box
const BACK_IMG = "res://images/backgrounds/backbutton.png"  # header back button image
var _leaving := false
var ad_reserve := 0.0   # banner ke liye neeche chhodi gayi jagah
func _ready():
	_build_ui()
	_fade_in()
	Analytics.screen("worlds")
	#AdManager.preload_interstitial()
	if RemoteConfig.get_flag("common_show_banner"):
		AdManager.show_banner("common")

func _notification(what):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()

func _exit_tree() -> void:
	AdManager.hide_banner("common")


func _go_back() -> void:
	if _leaving:
		return
	_leaving = true
	Analytics.track("worlds_back")
	AdManager.hide_banner("common")
	GameData.goto_scene("res://scenes/MainMenu.tscn")
	#AdManager.show_interstitial_common(func():
		#if is_instance_valid(self):
			#GameData.goto_scene("res://scenes/MainMenu.tscn")
	#)
	
func _fade_in():
	modulate.a = 0.0
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.25)


func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	SkyScene.build(self, "splash", false)
	var vw = size.x
	var vh = size.y

	# ---------- Header ----------
	var bsz = UiKit.HEADER_BTN_SZ
	var btn_size = bsz if typeof(bsz) == TYPE_VECTOR2 else Vector2(bsz, bsz)
	var back_btn = TextureButton.new()
	back_btn.texture_normal = load(BACK_IMG)
	back_btn.ignore_texture_size = true
	back_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.position = Vector2(20, UiKit.HEADER_TOP)
	back_btn.size = btn_size
	# tiny press feedback (darker while pressed)
	back_btn.button_down.connect(func(): back_btn.modulate = Color(0.8, 0.8, 0.8))
	back_btn.button_up.connect(func(): back_btn.modulate = Color(1, 1, 1))
	back_btn.pressed.connect(_go_back)
	add_child(back_btn)

	var title = Label.new()
	title.text = ""
	title.position = Vector2(0, UiKit.HEADER_TOP + 24)
	title.size = Vector2(vw, 50)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	title.add_theme_color_override("font_outline_color", Color(0.2, 0.3, 0.6))
	title.add_theme_constant_override("outline_size", 5)
	add_child(title)

	# ---------- Scrollable world list ----------
	ad_reserve = 70.0 if RemoteConfig.get_flag("common_show_banner") else 0.0
	var scroll_top = UiKit.HEADER_TOP + 116
	var scroll = UiKit.make_centered_scroll(Vector2(0, scroll_top), Vector2(vw, vh - scroll_top - ad_reserve))
	add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)

	var list = VBoxContainer.new()
	# Tile size is fixed from VISIBLE_TILES. Long chapters do not wrap:
	# each row scrolls horizontally (page itself scrolls vertically).
	var list_w = min(LIST_MAX_W, vw - 16.0)
	_calc_box_size(list_w)
	list.custom_minimum_size = Vector2(list_w, 0)
	list.add_theme_constant_override("separation", 22)
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	center.add_child(list)

	for w in range(GameData.get_world_count()):
		list.add_child(_make_world_section(w))


# Tile size is chosen so about VISIBLE_TILES tiles fit in one row.
# Chapters with more tiles scroll left <-> right inside their row.
func _calc_box_size(list_w: float) -> void:
	var inner = list_w - ROW_PAD * 2.0 - SCROLL_PAD * 2.0
	_gap = clampf(inner * 0.012, 5.0, 10.0)
	_box = clampf((inner - _gap * (VISIBLE_TILES - 1.0)) / VISIBLE_TILES, MIN_BOX, MAX_BOX)


func _make_world_section(world_idx: int) -> Control:
	var section = VBoxContainer.new()
	section.add_theme_constant_override("separation", 12)
	section.mouse_filter = Control.MOUSE_FILTER_PASS

	# One white rounded row per chapter (like the reference design).
	for c in range(GameData.get_world_chapter_count(world_idx)):
		section.add_child(_make_chapter_row(world_idx, c))

	return section


# One chapter = one white row:
#   [ fixed chapter-number box ] [ scrollable: level boxes ... ]
#   - first box (chapter number) -> always fixed on the left, NEVER scrolls
#   - level already reached      -> green open-lock box (unlock.png)
#   - level not reached yet      -> grey lock box (lock.png)
# Tapping a reached tile starts that level directly (GameScreen).
func _make_chapter_row(world_idx: int, chapter_idx: int) -> Control:
	var r = GameData.get_chapter_range(world_idx, chapter_idx)

	var row = PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.98, 1.0, 0.96)
	sb.set_corner_radius_all(24)
	sb.content_margin_left = ROW_PAD
	sb.content_margin_right = ROW_PAD
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.shadow_color = Color(0, 0.2, 0.5, 0.18)
	sb.shadow_size = 6
	row.add_theme_stylebox_override("panel", sb)

	# Row = [fixed chapter box] + [scrollable level boxes]
	var outer = HBoxContainer.new()
	outer.add_theme_constant_override("separation", int(_gap))
	outer.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(outer)

	# --- Fixed first box (chapter number) - never scrolls ---
	var fixed_pad = MarginContainer.new()
	fixed_pad.add_theme_constant_override("margin_left", int(SCROLL_PAD))
	fixed_pad.add_theme_constant_override("margin_right", 0)
	fixed_pad.add_theme_constant_override("margin_top", int(SCROLL_PAD))
	fixed_pad.add_theme_constant_override("margin_bottom", int(SCROLL_PAD + _box * BOTTOM_EXTRA))
	fixed_pad.mouse_filter = Control.MOUSE_FILTER_PASS
	outer.add_child(fixed_pad)
	fixed_pad.add_child(_make_level_box(r.x, world_idx, chapter_idx))

	# --- Scrollable part: remaining levels of this chapter ---
	# If the line is wider than the row, it scrolls left <-> right.
	var hscroll = ScrollContainer.new()
	hscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER  # scrollable, bar hidden
	hscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hscroll.mouse_filter = Control.MOUSE_FILTER_PASS
	outer.add_child(hscroll)

	var pad = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 0)
	pad.add_theme_constant_override("margin_right", int(SCROLL_PAD))
	pad.add_theme_constant_override("margin_top", int(SCROLL_PAD))
	pad.add_theme_constant_override("margin_bottom", int(SCROLL_PAD + _box * BOTTOM_EXTRA))
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	hscroll.add_child(pad)

	var flow = HBoxContainer.new()
	flow.add_theme_constant_override("separation", int(_gap))
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_child(flow)

	# r.x is the fixed box above, so the scrolling tiles start at r.x + 1
	for lvl in range(r.x + 1, r.y + 1):
		flow.add_child(_make_level_box(lvl, world_idx, chapter_idx))

	return row


# Finds the visible (non-transparent) rectangle of a tile png, in texture
# pixels. Done once per png (on a small 64px copy) and cached.
var _fit_cache := {}
func _fit_for(path: String, tex: Texture2D) -> Rect2:
	if _fit_cache.has(path):
		return _fit_cache[path]
	var result = Rect2(Vector2.ZERO, tex.get_size())   # fallback: whole image
	var im: Image = tex.get_image()
	if im != null:
		if im.is_compressed():
			im.decompress()
		var tsz = Vector2(im.get_width(), im.get_height())
		var k = 64.0 / maxf(tsz.x, tsz.y)
		var small: Image = im.duplicate()
		small.resize(maxi(1, int(tsz.x * k)), maxi(1, int(tsz.y * k)), Image.INTERPOLATE_BILINEAR)
		var minx = small.get_width()
		var miny = small.get_height()
		var maxx = -1
		var maxy = -1
		for y in range(small.get_height()):
			for x in range(small.get_width()):
				if small.get_pixel(x, y).a > 0.6:
					minx = mini(minx, x)
					miny = mini(miny, y)
					maxx = maxi(maxx, x)
					maxy = maxi(maxy, y)
		if maxx >= 0:
			result = Rect2(Vector2(minx, miny) / k, Vector2(maxx - minx + 1, maxy - miny + 1) / k)
	_fit_cache[path] = result
	return result


func _make_level_box(lvl: int, world_idx: int, chapter_idx: int) -> Control:
	var unlocked = GameData.is_level_unlocked(lvl)
	var is_current = unlocked and lvl == GameData.max_level
	# First tile of a chapter shows the CHAPTER number (1, 2, 3 ...); the other reached tiles
	# show the open-lock (unlock.png) image; unreached ones show lock.png.
	var is_first = lvl == GameData.get_chapter_range(world_idx, chapter_idx).x
	var show_number = is_first   # chapter number is shown even if the chapter is still locked

	var box = Button.new()
	box.custom_minimum_size = Vector2(_box, _box)
	box.text = ""
	box.focus_mode = Control.FOCUS_NONE
	box.disabled = not unlocked
	# PASS so swipe-to-scroll still works when the finger starts on a box.
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var empty = StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		box.add_theme_stylebox_override(state, empty)

	var img_path = IMG_LOCKED
	if is_first:
		img_path = IMG_UNLOCKED
	elif unlocked:
		img_path = IMG_OPENED
	if ResourceLoader.exists(img_path):
		var tex: Texture2D = load(img_path)
		# Every png has a different amount of transparent padding, so we
		# measure the real visible tile and scale/position the image so the
		# visible part fills EXACTLY the box -> all tiles same size, same line.
		var fit: Rect2 = _fit_for(img_path, tex)
		var s = _box / maxf(fit.size.x, fit.size.y)
		var img = TextureRect.new()
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_SCALE
		img.texture = tex
		img.size = tex.get_size() * s
		img.position = -fit.position * s + (Vector2(_box, _box) - fit.size * s) / 2.0
		box.add_child(img)
	else:
		# Fallback if the png is missing, so the screen never looks empty.
		var fb = Panel.new()
		fb.set_anchors_preset(Control.PRESET_FULL_RECT)
		fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fsb = StyleBoxFlat.new()
		fsb.bg_color = Color(0.55, 0.78, 0.25) if (unlocked or is_first) else Color(0.86, 0.9, 0.96)
		fsb.set_corner_radius_all(12)
		fb.add_theme_stylebox_override("panel", fsb)
		box.add_child(fb)

	if show_number:
		var num = Label.new()
		# Chapter number (1, 2, 3 ...), NOT the first level's number.
		var chapter_no = GameData.get_flat_chapter_index(world_idx, chapter_idx) + 1
		num.text = str(chapter_no)
		num.set_anchors_preset(Control.PRESET_FULL_RECT)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num.add_theme_font_size_override("font_size", int(_box * (0.46 if chapter_no < 100 else 0.34)))
		num.add_theme_color_override("font_color", Color(1, 1, 1))
		num.add_theme_color_override("font_outline_color", Color(0.1, 0.35, 0.05, 0.9))
		num.add_theme_constant_override("outline_size", maxi(2, int(_box * 0.07)))
		box.add_child(num)

	if unlocked:
		box.pressed.connect(func():
			Analytics.track("worlds_level_click", {
				"level": lvl,
				"world": world_idx,
				"chapter": chapter_idx,
				"is_current": is_current,
			})
			GameData.level = lvl
			GameData.goto_scene("res://scenes/GameScreen.tscn")
		)

	if is_current:
		var dot = Panel.new()
		var dot_sz = _box * 0.27
		dot.position = Vector2(_box - dot_sz, -2)
		dot.size = Vector2(dot_sz, dot_sz)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dsb = StyleBoxFlat.new()
		dsb.bg_color = Color(1, 0.85, 0.2)
		dsb.set_corner_radius_all(int(dot_sz / 2.0))
		dsb.border_width_left = 2
		dsb.border_width_top = 2
		dsb.border_width_right = 2
		dsb.border_width_bottom = 2
		dsb.border_color = Color(1, 1, 1)
		dot.add_theme_stylebox_override("panel", dsb)
		box.add_child(dot)

	return box
