class_name UiKit
extends RefCounted
# Shared UI builder helpers so every screen (MainMenu, GameScreen,
# SettingsScreen, ChaptersScreen, ...) builds buttons/pills/backgrounds
# the same way instead of each having its own copy-pasted version.

# Y position for the top row of header buttons/pills (settings, back,
# dots, login, coins...) on every screen. Kept as one shared constant
# so it can be tuned once - this value leaves clearance below the
# iPhone notch / Dynamic Island / status bar area instead of sitting
# flush at the very top edge. Used as a FALLBACK by safe_top() below
# on devices/platforms that can't report a real safe area.
const HEADER_TOP := 64.0

# ---------------------------------------------------------------
# Responsive helpers
# ---------------------------------------------------------------
# Every screen was originally hand-tuned against this reference
# canvas (matches project.godot's viewport_width/viewport_height).
# The project's stretch mode is canvas_items + aspect "expand", which
# means a Control's own `.size` already reports the REAL visible
# canvas area for the device it's running on - and that area's shape
# changes with the device: an iPad (nearly square) reports a smaller
# height relative to its width than a tall iPhone does. Any position
# written as a fixed number (e.g. "750.0") was only ever correct for
# the one aspect ratio it was tuned on; on every other device it
# either overlaps the row below it (short/square screens) or leaves a
# big gap (very tall screens). The helpers below fix that by scaling
# design-space numbers by how much real height/width is actually
# available on THIS device, instead of assuming DESIGN_H/DESIGN_W.
const DESIGN_W := 720.0
const DESIGN_H := 1280.0

# The real, live visible size of the screen `node` is drawn on.
static func screen_size(node: Control) -> Vector2:
	return node.get_viewport_rect().size

# Scale factor between this device's real visible height and the
# design canvas height. > 1 on devices with relatively MORE vertical
# room than the design (tall phones), < 1 on devices with relatively
# LESS (iPads, wide phones in the "expand" aspect mode).
static func vscale(node: Control) -> float:
	return screen_size(node).y / DESIGN_H

# Converts a Y coordinate that was designed against DESIGN_H into the
# equivalent Y on this device's real height, keeping the same
# proportion of screen used instead of a fixed pixel count.
static func y(node: Control, design_y: float) -> float:
	return design_y * vscale(node)

# Same idea for a vertical gap/height measured in design units.
static func dy(node: Control, design_delta: float) -> float:
	return design_delta * vscale(node)

# Real safe-area top inset (iPhone notch / Dynamic Island / Android
# status bar / cutouts), converted from physical device pixels into
# this Control's own canvas coordinate space, so header buttons never
# sit under a notch on any device. Falls back to HEADER_TOP if the
# platform can't report a safe area (desktop, editor, older devices).
static func safe_top(node: Control) -> float:
	var win_h = DisplayServer.window_get_size().y
	if win_h <= 0:
		return HEADER_TOP
	var inset = DisplayServer.get_display_safe_area().position.y
	if inset <= 0:
		return HEADER_TOP
	return max(HEADER_TOP, inset * screen_size(node).y / win_h)

# Real safe-area bottom inset (home indicator / gesture bar), in this
# Control's own canvas coordinate space. 0 if none is reported.
static func safe_bottom(node: Control) -> float:
	var win_size = DisplayServer.window_get_size()
	if win_size.y <= 0:
		return 0.0
	var safe_rect = DisplayServer.get_display_safe_area()
	var bottom_inset = win_size.y - (safe_rect.position.y + safe_rect.size.y)
	if bottom_inset <= 0:
		return 0.0
	return bottom_inset * screen_size(node).y / win_size.y

# Shared theme palette - warm wood/orange, matching the game's mahjong-
# parlor look, instead of the old navy-blue/green colors. Change these
# in one place and every screen's pills/panels/buttons follow.
const THEME_PANEL := Color(0.42, 0.24, 0.12, 0.92)      # brown wood panel/pill background
const THEME_PANEL_BORDER := Color(0.85, 0.65, 0.32, 0.9) # warm gold border
const THEME_ACCENT := Color(0.88, 0.5, 0.1)              # orange - main CTA (Level button, active states)
const THEME_ACCENT_BORDER := Color(0.55, 0.28, 0.06)     # darker orange/brown border for accent
const THEME_LOCKED := Color(0.28, 0.22, 0.16, 0.75)      # muted brown for locked/inactive states


# A small round button. If icon_path is given and the file actually
# exists, the button shows that image instead of its text (text stays
# as a safe fallback so nothing breaks if the image isn't added yet).
const ROUND_BUTTON_BG := "res://images/backgrounds/button.png"

static func make_round_button(txt: String, pos: Vector2, sz: float, icon_path: String = "") -> Button:
	var b = Button.new()
	b.text = txt
	b.position = pos
	b.custom_minimum_size = Vector2(sz, sz)
	b.size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(sz * 0.4))
	var sb: StyleBox
	if ResourceLoader.exists(ROUND_BUTTON_BG):
		var st = StyleBoxTexture.new()
		st.texture = load(ROUND_BUTTON_BG)
		sb = st
	else:
		var fsb = StyleBoxFlat.new()
		fsb.bg_color = THEME_PANEL
		fsb.set_corner_radius_all(int(sz / 2))
		fsb.border_width_left = 3
		fsb.border_width_top = 3
		fsb.border_width_right = 3
		# Bottom border noticeably thicker than the other 3 sides - this
		# is what reads as a chunky pressable "3D" game button (a baked-
		# in shadow lip) instead of a flat outlined circle.
		fsb.border_width_bottom = int(sz * 0.09) + 3
		fsb.border_color = THEME_PANEL_BORDER
		sb = fsb
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Color(1, 1, 1))

	if icon_path != "" and ResourceLoader.exists(icon_path):
		b.text = ""
		# button.png's own artwork has a gold ring baked in, so only
		# the inner ~56% (diameter) of the button square is actual
		# fillable circle - an icon at 0.55 of the FULL button size
		# was therefore overflowing past the button art on every
		# screen (back/settings/cart/dot/hint/lock/mix/undo). 0.4
		# keeps a square icon fully inside that inner circle with a
		# small safety margin.
		var icon_sz = sz * 0.4
		# The dark inner disc drawn inside button.png is NOT exactly
		# centered in its own square canvas - it sits a bit higher
		# (and very slightly left of) the canvas's geometric center
		# (measured from the source art: center at roughly 48.8% of
		# width, 44.8% of height, instead of 50%/50%). Centering the
		# icon on the raw sz/2,sz/2 box therefore made every icon
		# look pushed down (gap above, touching the ring below).
		# Center on the disc's real midpoint instead.
		const BTN_ART_CENTER_X_FRAC := 0.488
		const BTN_ART_CENTER_Y_FRAC := 0.448
		var icon = TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(icon_sz, icon_sz)
		icon.size = Vector2(icon_sz, icon_sz)
		icon.position = Vector2(
			sz * BTN_ART_CENTER_X_FRAC - icon_sz / 2.0,
			sz * BTN_ART_CENTER_Y_FRAC - icon_sz / 2.0
		)
		icon.clip_contents = true
		icon.texture = load(icon_path)
		b.add_child(icon)

	add_press_bounce(b)
	return b


# How much of the plate button is safe to put an icon on. mainbg.png
# paints a thick rounded rim around its edge, so an icon bigger than
# this runs into (or over) that rim instead of sitting inside it.
const PLATE_ICON_FRAC := 0.42

# A button drawn on a soft rounded "plate" background
# (images/backgrounds/mainbg.png) with an icon centred on top - used
# for the header back/settings buttons.
const PLATE_BUTTON_BG := "res://images/backgrounds/mainbg.png"

# Header button size (back / prev / next / settings / dot...) - same as the
# MainMenu header buttons so every screen's top buttons match.
const HEADER_BTN_SZ := 104.0

# mainbg.png's own canvas has extra transparent padding ABOVE the
# plate art (the drawn plate sits lower in its square canvas than the
# canvas's own geometric middle), so centering an icon on sz/2 put it
# noticeably above the plate's real visual centre - a small gap above
# the icon, a much bigger gap below it. Measured straight from the
# source art: the plate's real centre sits at ~50% across but ~55%
# down, not 50%/50%.
const PLATE_ART_CENTER_X_FRAC := 0.50
const PLATE_ART_CENTER_Y_FRAC := 0.55

static func make_plate_button(txt: String, pos: Vector2, sz: float, icon_path: String = "", icon_frac: float = 0.42) -> Button:
	if not ResourceLoader.exists(PLATE_BUTTON_BG):
		return make_round_button(txt, pos, sz, icon_path)
	var b = Button.new()
	b.text = txt
	b.position = pos
	b.custom_minimum_size = Vector2(sz, sz)
	b.size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(sz * 0.36))
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	var st = StyleBoxTexture.new()
	st.texture = load(PLATE_BUTTON_BG)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, st)

	if icon_path != "" and ResourceLoader.exists(icon_path):
		b.text = ""
		var icon_sz = sz * icon_frac
		var icon = TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(icon_sz, icon_sz)
		icon.size = Vector2(icon_sz, icon_sz)
		icon.position = Vector2(
			sz * PLATE_ART_CENTER_X_FRAC - icon_sz / 2.0,
			sz * PLATE_ART_CENTER_Y_FRAC - icon_sz / 2.0
		)
		icon.texture = load(icon_path)
		b.add_child(icon)

	add_press_bounce(b)
	return b


# A round button whose ARTWORK IS THE WHOLE IMAGE - the icon is already
# painted into the source PNG (res://images/backgrounds/back.png,
# magic.png, suffle.png). Unlike make_round_button, this does NOT draw
# button.png underneath and does NOT add a separate icon child, so the
# button looks exactly like the supplied art at any size. Falls back to
# make_round_button (text + generic button art) if the image is missing.
static func make_image_button(pos: Vector2, sz: float, image_path: String, fallback_text: String = "") -> Button:
	if not ResourceLoader.exists(image_path):
		return make_round_button(fallback_text, pos, sz)
	var b = Button.new()
	b.text = ""
	b.position = pos
	b.custom_minimum_size = Vector2(sz, sz)
	b.size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	var st = StyleBoxTexture.new()
	st.texture = load(image_path)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, st)
	add_press_bounce(b)
	return b


# Attaches a tactile "juicy" press animation to any BaseButton - a quick
# squash on press, a little overshoot pop back to normal size on
# release. Call this on every interactive button so taps feel alive
# instead of flat/instant. Safe to call more than once on the same
# button (guarded by a meta flag). make_round_button already calls
# this automatically; call it manually on custom-built buttons (the
# big Level CTA, EditTilesetScreen's Select buttons, etc.) too.
static func add_press_bounce(btn: BaseButton, squash: float = 0.92) -> void:
	if btn.has_meta("_juicy_bound"):
		return
	btn.set_meta("_juicy_bound", true)
	btn.pivot_offset = btn.size / 2.0
	btn.resized.connect(func(): btn.pivot_offset = btn.size / 2.0)
	btn.button_down.connect(func():
		if not is_instance_valid(btn):
			return
		var t = btn.create_tween()
		t.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_property(btn, "scale", Vector2(squash, squash), 0.06)
	)
	btn.button_up.connect(func():
		if not is_instance_valid(btn):
			return
		var t = btn.create_tween()
		t.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	)


# Returns a 2-color-gradient StyleBoxTexture built from a pre-rendered
# 9-slice PNG (res://images/tiles/profile/*.png - rounded rect or pill,
# vertical gradient fill, baked-in border) if that image exists;
# otherwise falls back to a plain flat-color StyleBoxFlat so nothing
# breaks if the art hasn't been added yet. `margin` should be roughly
# the corner-radius + border-width baked into the source PNG, so the
# rounded corners/border don't get stretched when the box is resized.
static func make_bg_stylebox(texture_path: String, margin: int, fallback: StyleBoxFlat) -> StyleBox:
	if ResourceLoader.exists(texture_path):
		var st = StyleBoxTexture.new()
		st.texture = load(texture_path)
		st.texture_margin_left = margin
		st.texture_margin_right = margin
		st.texture_margin_top = margin
		st.texture_margin_bottom = margin
		return st
	return fallback


const MAIN_BUTTON_BG := "res://images/backgrounds/mainbtn.png"

# Same idea as make_round_button, but for the big wide CTA-style panels
# (Daily Challenge pill, Level button) using mainbtn.png as the art.
static func make_main_button_stylebox(fallback_color: Color) -> StyleBox:
	if ResourceLoader.exists(MAIN_BUTTON_BG):
		var st = StyleBoxTexture.new()
		st.texture = load(MAIN_BUTTON_BG)
		st.texture_margin_left = 90
		st.texture_margin_right = 90
		return st
	var fsb = StyleBoxFlat.new()
	fsb.bg_color = fallback_color
	fsb.set_corner_radius_all(35)
	return fsb


# The Main Menu's own "LEVEL X" button art (images/backgrounds/level.png),
# used instead of the generic mainbtn.png pill so the level button gets
# its own distinct look. Falls back to make_main_button_stylebox's
# mainbtn.png/flat-colour chain if level.png hasn't been added yet, so
# nothing breaks in the meantime.
const LEVEL_BUTTON_BG := "res://images/backgrounds/level.png"

static func make_level_button_stylebox(fallback_color: Color) -> StyleBox:
	if ResourceLoader.exists(LEVEL_BUTTON_BG):
		var st = StyleBoxTexture.new()
		var tex = load(LEVEL_BUTTON_BG)
		st.texture = tex
		# The left/right margin has to cover the FULL rounded cap
		# (radius == half the source image's height), or Godot's
		# 3-slice stretch squashes the cap horizontally instead of
		# leaving it untouched - that's what was making the "round"
		# ends of the level button look flattened/distorted at
		# runtime instead of matching level.png's actual pill shape.
		var cap = tex.get_height() / 2.0
		st.texture_margin_left = cap
		st.texture_margin_right = cap
		return st
	return make_main_button_stylebox(fallback_color)


static func make_pill(pos: Vector2, sz: Vector2, color: Color, border_alpha: float = 0.5) -> Panel:
	var p = Panel.new()
	p.position = pos
	p.size = sz
	var sb = StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(sz.y / 2))
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1, 1, 1, border_alpha)
	p.add_theme_stylebox_override("panel", sb)
	return p


# Small numbered badge (used for undo/hint/shuffle counts) pinned to the
# bottom-right corner of a button.
static func make_badge(parent_btn: Control, count: int) -> Label:
	var badge = Panel.new()
	badge.size = Vector2(28, 28)
	badge.position = parent_btn.size - Vector2(14, 14)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.9, 0.15, 0.2)
	sb.set_corner_radius_all(14)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1, 1, 1)
	badge.add_theme_stylebox_override("panel", sb)
	parent_btn.add_child(badge)
	var lbl = Label.new()
	lbl.text = str(count)
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	badge.add_child(lbl)
	return lbl


# A vertically-scrolling area whose content is always perfectly
# centered horizontally, no matter the device's real screen width.
#
# This replaces the old "list.position = Vector2((vw-680)/2, 0)"
# pattern used on ChaptersScreen/EditTilesetScreen/ChapterLevelsScreen.
# That pattern never actually worked: a ScrollContainer (like every
# Container node) repositions its direct children itself every frame,
# so any manually-set `.position` on that direct child is silently
# overridden - the child was always forced back to x=0, which is
# exactly why content sat flush against the LEFT edge with a big
# empty gap on the right on real devices.
#
# Fix: put a CenterContainer as the ScrollContainer's direct child
# (which IS allowed to be auto-positioned/full width by the scroll
# view) and add your real content as a child of THAT CenterContainer.
# CenterContainer centers its child automatically and correctly,
# with no manual math needed.
#
# Also hides the scrollbar's visible track/grabber (so it looks like
# an iOS-style overlay scroll with no visible line) while leaving
# mouse-wheel / touch-drag scrolling fully working.
#
# Usage:
#   var scroll = UiKit.make_centered_scroll(Vector2(0, top), Vector2(vw, vh - top))
#   add_child(scroll)
#   var center: CenterContainer = scroll.get_child(0)
#   var list = VBoxContainer.new()
#   list.custom_minimum_size = Vector2(min(680.0, vw - 40.0), 0)
#   center.add_child(list)
static func make_centered_scroll(pos: Vector2, sz: Vector2) -> ScrollContainer:
	var scroll = ScrollContainer.new()
	scroll.position = pos
	scroll.size = sz
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var vbar = scroll.get_v_scroll_bar()
	if vbar:
		# Alpha-hide instead of removing it - swipe/drag/wheel
		# scrolling keeps working exactly the same, only the visible
		# track+grabber line disappears (matches native iOS feel).
		vbar.modulate = Color(1, 1, 1, 0)

	var center = CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(center)

	return scroll


# Adds a full-screen background to `parent`: a flat fallback color,
# plus (on top of it) an image, depending on `mode`:
#   "progress" - the background of the CHAPTER the player is currently
#                on. It steps forward exactly like the cards on the
#                Worlds screen (levels 1-4 -> bg1.png, 5-8 -> bg2.png,
#                9-12 -> bg3.png, 13-20 -> bg4.png, ...) and is the
#                same on every screen in the app, so the whole app
#                visually advances as the player progresses.
#                ("api" is kept as an alias for this so the older
#                call sites keep working - the Theme popup's
#                selected-background image is NOT used any more.)
#   "static"   - a single fixed image, res://images/backgrounds/main.png.
#                Used only on Main Menu.
#   "none"     - flat fallback_color only, no image.
# `level_override` lets a screen pin the background to a specific level
# instead of the player's frontier level - GameScreen passes the level
# actually being played so replaying an early level shows that level's
# chapter art.
# Call this FIRST in _build_ui(), before any other UI, so everything
# else draws on top of it.
static func add_screen_background(parent: Control, fallback_color: Color, mode: String = "progress", level_override: int = -1):
	var bg = ColorRect.new()
	bg.color = fallback_color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)

	match mode:
		"none":
			return
		"static":
			var path = "res://images/backgrounds/main.png"
			if ResourceLoader.exists(path):
				_add_bg_texture(parent, load(path))
		_:
			# "progress" (and the legacy "api" alias).
			var src := ""
			if level_override < 0:
				src = GameData.get_progress_background_source()
			else:
				src = GameData.get_background_source_for_level(level_override)
			if src == "":
				return
			if src.begins_with("http://") or src.begins_with("https://"):
				var cached = RemoteAssets.get_cached_texture(src)
				if cached:
					_add_bg_texture(parent, cached)
				else:
					RemoteAssets.get_texture(src, func(tex):
						if tex and is_instance_valid(parent):
							_add_bg_texture(parent, tex)
					)
			elif ResourceLoader.exists(src):
				_add_bg_texture(parent, load(src))


# The gameplay screen's own background art. Unlike add_screen_background
# (which steps through the chapter photos bg1..bg11 as the player
# progresses), this is ONE fixed patterned image behind the board, so
# the tiles/tray/buttons always read clearly instead of competing with a
# detailed landscape photo.
const GAME_SCREEN_BG := "res://images/backgrounds/background.png"

static func add_image_background(parent: Control, fallback_color: Color, path: String = GAME_SCREEN_BG):
	var bg = ColorRect.new()
	bg.color = fallback_color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)
	if ResourceLoader.exists(path):
		# false: GameScreen's own background pattern was already tuned
		# to stay pale so tiles/tray/text read clearly against it - the
		# darkening below is for the bright chapter photos (bg1.jpeg,
		# bg2.jpeg, ...) used everywhere else, not this one.
		_add_bg_texture(parent, load(path), false)


# How much every chapter/progress background photo (bg1.jpeg, bg2.jpeg,
# ..., main.png) is dimmed so white text/buttons/cards sitting on top
# of a bright photo stay readable. 0 = no dim, 1 = fully black.
const BG_DIM_ALPHA := 0.35

static func _add_bg_texture(parent: Control, tex: Texture2D, dim: bool = true):
	var img = TextureRect.new()
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.clip_contents = true
	img.texture = tex
	parent.add_child(img)

	if dim:
		var dimmer = ColorRect.new()
		dimmer.color = Color(0, 0, 0, BG_DIM_ALPHA)
		dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
		dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(dimmer)


# Loads an image into `rect.texture`, whether `src` is a local res://
# path or a remote URL (backed by RemoteAssets' download+disk cache).
# Safe even if `rect` gets freed before a remote fetch finishes.
static func load_image_source(rect: TextureRect, src: String):
	if src == "":
		return
	if src.begins_with("http://") or src.begins_with("https://"):
		var cached = RemoteAssets.get_cached_texture(src)
		if cached:
			rect.texture = cached
		else:
			RemoteAssets.get_texture(src, func(tex):
				if tex and is_instance_valid(rect):
					rect.texture = tex
			)
	elif ResourceLoader.exists(src):
		rect.texture = load(src)


# ---------------------------------------------------------------
# 3-slice popup card (banner on top, plain body, rounded bottom)
# ---------------------------------------------------------------
# The popup art (popup.png / tilespopup.png) is a banner + a plain cream
# body. To let a card be ANY height without squashing the banner/leaves,
# the art is cut into three horizontal slices: the top (banner) and the
# bottom (rounded corners) are drawn at the same uniform scale as the
# card's width, and only the plain middle slice is stretched vertically.
# top_frac / bottom_frac are fractions of the TEXTURE height, so a
# higher-resolution replacement of the same art keeps working unchanged.
# Returns Vector2(top_height, bottom_height) in card pixels for card_w.
static func slice_metrics(tex_path: String, top_frac: float, bottom_frac: float, card_w: float) -> Vector2:
	if not ResourceLoader.exists(tex_path):
		return Vector2(card_w * 0.3, 24.0)
	var tex: Texture2D = load(tex_path)
	var s = card_w / float(tex.get_width())
	var th = float(tex.get_height())
	return Vector2(round(th * top_frac) * s, round(th * bottom_frac) * s)


static func make_sliced_card(tex_path: String, top_frac: float, bottom_frac: float, card_w: float, card_h: float) -> Control:
	var holder = Control.new()
	holder.size = Vector2(card_w, card_h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not ResourceLoader.exists(tex_path):
		var panel = Panel.new()
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color("FBEBD1")
		sb.set_corner_radius_all(28)
		panel.add_theme_stylebox_override("panel", sb)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(panel)
		return holder

	var tex: Texture2D = load(tex_path)
	var tw = float(tex.get_width())
	var th = float(tex.get_height())
	var s = card_w / tw
	var top_px = round(th * top_frac)
	var bot_px = round(th * bottom_frac)
	var top_h = top_px * s
	var bot_h = bot_px * s
	var mid_h = max(0.0, card_h - top_h - bot_h)
	_add_slice(holder, tex, Rect2(0, 0, tw, top_px), Vector2(0, 0), Vector2(card_w, top_h))
	# 1px overlap on each side of the stretched middle hides hairline seams.
	_add_slice(holder, tex, Rect2(0, top_px, tw, th - top_px - bot_px), Vector2(0, top_h - 1.0), Vector2(card_w, mid_h + 2.0))
	_add_slice(holder, tex, Rect2(0, th - bot_px, tw, bot_px), Vector2(0, card_h - bot_h), Vector2(card_w, bot_h))
	return holder


static func _add_slice(parent: Control, tex: Texture2D, region: Rect2, pos: Vector2, sz: Vector2) -> void:
	var at = AtlasTexture.new()
	at.atlas = tex
	at.region = region
	at.filter_clip = true
	var r = TextureRect.new()
	r.texture = at
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.position = pos
	r.size = sz
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


# ---------------------------------------------------------------
# Popup font (Baloo Bhai 2 Bold)
# ---------------------------------------------------------------
# One shared loader for SettingsPopup + TilesPopup so both popups always
# use the same font. It tries the usual paths first and, if the font file
# was put in a different folder, searches res:// for BalooBhai2-Bold.ttf so
# the text never silently falls back to the default font.
const POPUP_FONT_PATHS := [
	"res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf",
	"res://fonts/BalooBhai2-Bold.ttf",
	"res://fonts/Baloo_Bhai_2/BalooBhai2-Bold.ttf",
	"res://font/BalooBhai2-Bold.ttf",
	"res://assets/fonts/BalooBhai2-Bold.ttf",
]
static var _popup_font: Font = null


static func get_popup_font() -> Font:
	if _popup_font != null:
		return _popup_font
	for p in POPUP_FONT_PATHS:
		if ResourceLoader.exists(p):
			_popup_font = load(p)
			return _popup_font
	var found = _find_font_file("res://", 0)
	if found != "":
		_popup_font = load(found)
		return _popup_font
	push_warning("UiKit: BalooBhai2-Bold.ttf not found - using fallback font")
	return ThemeDB.fallback_font


static func _find_font_file(dir_path: String, depth: int) -> String:
	if depth > 6:
		return ""
	for f in DirAccess.get_files_at(dir_path):
		# Exported builds list "x.ttf.import" / "x.ttf.remap" instead of x.ttf.
		var clean = f.trim_suffix(".import").trim_suffix(".remap")
		if clean.to_lower() == "baloobhai2-bold.ttf":
			return dir_path.path_join(clean)
	for d in DirAccess.get_directories_at(dir_path):
		if d.begins_with(".") or d == "addons":
			continue
		var r = _find_font_file(dir_path.path_join(d), depth + 1)
		if r != "":
			return r
	return ""


# ---------------------------------------------------------------
# Shared popup metrics (SettingsPopup + TilesPopup use the SAME card
# width and the SAME close (X) button size/position).
# ---------------------------------------------------------------
const POPUP_WIDTH_FRAC := 0.94    # card width as a fraction of screen width
const POPUP_SHRINK := 0.94       # card art is this much narrower; contents keep their size
const POPUP_MAX_W := 760.0        # cap for tablets
const POPUP_CLOSE_REF := 64.0     # X size in reference px (scaled by u)
const POPUP_CLOSE_OUT := 0.30     # fraction of the X that hangs OUTSIDE the card edge


static func popup_card_width(vp: Vector2) -> float:
	return minf(vp.x * POPUP_WIDTH_FRAC, POPUP_MAX_W)


# `drop` = how far (in ref px) the X sits above the bottom of the banner.
static func add_popup_close(card: Control, card_w: float, top_h: float, u: float,
		drop: float, on_close: Callable) -> void:
	var sz = POPUP_CLOSE_REF * u
	var btn = make_image_button(
		Vector2(card_w - sz * (1.0 - POPUP_CLOSE_OUT), top_h - drop * u), sz,
		"res://images/backgrounds/close.png", "X")
	btn.z_index = 5
	btn.pressed.connect(on_close)
	card.add_child(btn)
