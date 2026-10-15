class_name ThemePopup
extends Control
# "Theme" popup: lets the player pick a Background (from the live
# GET /api/backgrounds list) and a Tiles set (from the live
# GET /api/tiles list, grouped into GameData.TILESETS). Works as a
# full-screen overlay on top of whichever screen opened it - open it
# from anywhere with:
#
#   ThemePopup.open(self)
#
# Tapping a card selects it immediately (like EditTilesetScreen); the
# Confirm button just saves + reloads the current screen so the new
# background/tileset shows right away everywhere it's used.

const TAB_ACTIVE_COLOR := Color(0.55, 0.32, 0.15)
const TAB_IDLE_COLOR := Color(0.87, 0.76, 0.6)

# ---- Card palette (parchment body border, matches header.png wood tone) ----
const WOOD_MID := Color(0.5, 0.28, 0.12)

# header.png is 2169x725px. Hardcoded (not read from the texture at
# runtime) so the layout never depends on the texture finishing its
# load/import in time - that was the root cause of the header
# rendering huge and blowing up the whole popup layout.
const HEADER_ASPECT := 725.0 / 2169.0

# ---------------------------------------------------------------
# Themed art (res://images/tiles/Theme/) - the whole popup body,
# the two tab pills, the tile-row background plate and the Confirm
# pill are all pre-rendered images now instead of flat StyleBoxFlat
# panels. Every lookup below is guarded with ResourceLoader.exists so
# nothing breaks if an image is ever renamed/removed.
# ---------------------------------------------------------------
const POPUP_BG_IMG := "res://images/tiles/Theme/popup.png"
const TAB_TILES_IMG := "res://images/tiles/Theme/Tiles.png"
const TAB_BACKGROUND_IMG := "res://images/tiles/Theme/background.png"
const ROW_BG_IMG := "res://images/tiles/Theme/bg.png"
const CONFIRM_IMG := "res://images/tiles/Theme/confirm.png"

# popup.png is 1303x1207. Its "Theme" wood banner + leaves occupy
# roughly the top ~22% - tabs start right below that, as a fraction
# of card_h so it stays correct no matter what height the card ends
# up drawn at.
const POPUP_BANNER_CLEAR_FRAC := 0.225

# Tiles.png / background.png / bg.png / confirm.png are all the same
# 2170x725 pill shape, so they all share one aspect ratio - height
# computed from width keeps every pill undistorted.
const PILL_ASPECT := 725.0 / 2170.0

var current_tab: String = "tiles"
var pending_background_id: int = -1
var pending_tileset: String = ""

var tiles_tab_btn: BaseButton
var bg_tab_btn: BaseButton
var body_holder: Control
var card_w: float
var card_h: float


static func open(parent_screen: Control) -> ThemePopup:
	var popup = ThemePopup.new()
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.z_index = 4096
	parent_screen.add_child(popup)
	return popup


func _ready():
	pending_background_id = GameData.get_effective_background_id()
	pending_tileset = GameData.selected_tileset
	modulate.a = 0.0
	_build_ui()
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.2)


func _close():
	var t = create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.15)
	t.finished.connect(func(): queue_free())


func _confirm():
	GameData.selected_tileset = pending_tileset
	GameData.save_game()
	queue_free()
	# Reload so every element that reads the selected background/
	# tileset (screen background, board tiles, previews...) rebuilds
	# with the new choice right away.
	get_tree().reload_current_scene()


func _build_ui():
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var vw = size.x
	var vh = size.y
	card_w = min(640.0, vw - 40.0)
	card_h = min(860.0, vh - 100.0)

	var card = Control.new()
	card.size = Vector2(card_w, card_h)
	card.position = Vector2((vw - card_w) / 2.0, (vh - card_h) / 2.0)
	card.clip_contents = true
	card.scale = Vector2(0.85, 0.85)
	card.pivot_offset = Vector2(card_w / 2, card_h / 2)
	dim.add_child(card)
	var t2 = create_tween()
	t2.tween_property(card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# ---------- Card frame: popup.png (the wood "Theme" banner +
	# leaves + parchment body is all baked into this one image, so no
	# separate header bar/title label is built anymore). Falls back to
	# the old flat parchment panel if the art is ever missing.
	if ResourceLoader.exists(POPUP_BG_IMG):
		var frame = TextureRect.new()
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.texture = load(POPUP_BG_IMG)
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.stretch_mode = TextureRect.STRETCH_SCALE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Round popup.png's own corners with a tiny shader mask instead
		# of drawing a separate border shape on top of it - only the
		# four corners of the image get clipped into a curve, the rest
		# of the artwork (leaves, banner, body) renders untouched.
		var round_shader = Shader.new()
		round_shader.code = """
shader_type canvas_item;
uniform float corner_radius : hint_range(0.0, 100.0) = 30.0;
uniform vec2 rect_size = vec2(640.0, 860.0);
void fragment() {
	vec2 uv = UV * rect_size;
	vec2 half_size = rect_size * 0.5;
	vec2 dist = abs(uv - half_size) - (half_size - corner_radius);
	float outside = length(max(dist, vec2(0.0)));
	float mask = 1.0 - smoothstep(corner_radius - 1.5, corner_radius + 1.5, outside);
	vec4 tex_color = texture(TEXTURE, UV);
	COLOR = tex_color;
	COLOR.a *= mask;
}
"""
		var round_mat = ShaderMaterial.new()
		round_mat.shader = round_shader
		round_mat.set_shader_parameter("corner_radius", 30.0)
		round_mat.set_shader_parameter("rect_size", Vector2(card_w, card_h))
		frame.material = round_mat
		card.add_child(frame)
	else:
		var panel = Panel.new()
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0.98, 0.93, 0.85)
		sb.set_corner_radius_all(28)
		sb.border_width_left = 4
		sb.border_width_top = 4
		sb.border_width_right = 4
		sb.border_width_bottom = 4
		sb.border_color = WOOD_MID
		panel.add_theme_stylebox_override("panel", sb)
		card.add_child(panel)
		_build_header(card, 74.0, "Theme")

	_build_close_button(card)

	# ---------- Tab (Tiles.png pill) ----------
	# The "Background" tab was removed: the app's background is no
	# longer a free choice from GET /api/backgrounds - it's driven by
	# progress instead (the chapter the player is on, stepping forward
	# level range by level range - see GameData.get_progress_background_source
	# / UiKit.add_screen_background). So this popup is Tiles-only now,
	# and its one remaining pill spans the full card width.
	var tabs_y = card_h * POPUP_BANNER_CLEAR_FRAC
	var tab_side_margin = 48.0
	var tab_w = card_w - tab_side_margin * 2.0
	var tab_h = tab_w * PILL_ASPECT
	tiles_tab_btn = _make_pill_button(TAB_TILES_IMG, "Tiles")
	tiles_tab_btn.position = Vector2(tab_side_margin, tabs_y)
	tiles_tab_btn.size = Vector2(tab_w, tab_h)
	tiles_tab_btn.pivot_offset = Vector2(tab_w, tab_h) / 2.0
	tiles_tab_btn.pressed.connect(func(): _switch_tab("tiles"))
	card.add_child(tiles_tab_btn)

	# ---------- Confirm (confirm.png pill) ----------
	# Capped like ProfileScreen's own confirm.png button, otherwise a
	# full-card-width pill at this aspect renders taller than a button
	# should be.
	var confirm_w = min(320.0, card_w - 48.0)
	var confirm_h = confirm_w * PILL_ASPECT
	var confirm_btn = _make_pill_button(CONFIRM_IMG, "Confirm")
	confirm_btn.position = Vector2((card_w - confirm_w) / 2.0, card_h - 24.0 - confirm_h)
	confirm_btn.size = Vector2(confirm_w, confirm_h)
	confirm_btn.pressed.connect(func(): _confirm())
	card.add_child(confirm_btn)

	# ---------- Body (sits between the tabs and the Confirm pill) ----------
	# Inset a bit from the card's own left/right edges - popup.png's
	# border curves inward near the corners, so content flush against
	# x=0/card_w visually pokes past the curve. This margin is shared
	# by both tabs.
	var body_margin = 20.0
	var body_top = tabs_y + tab_h + 18.0
	var body_bottom = confirm_btn.position.y - 16.0
	body_holder = Control.new()
	body_holder.position = Vector2(body_margin, body_top)
	body_holder.size = Vector2(max(0.0, card_w - body_margin * 2.0), max(0.0, body_bottom - body_top))
	card.add_child(body_holder)

	_switch_tab(current_tab)


# A button whose whole look comes from one pre-rendered pill image
# (Tiles.png / background.png / confirm.png). Falls back to a plain
# flat button with the given label if the image is missing, so
# nothing breaks while art is still being added.
func _make_pill_button(image_path: String, fallback_text: String) -> BaseButton:
	if ResourceLoader.exists(image_path):
		var btn = TextureButton.new()
		btn.texture_normal = load(image_path)
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.focus_mode = Control.FOCUS_NONE
		return btn

	var btn = Button.new()
	btn.text = fallback_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 22)
	var fsb = StyleBoxFlat.new()
	fsb.bg_color = Color(0.55, 0.32, 0.15)
	fsb.set_corner_radius_all(28)
	for state in ["normal", "hover", "pressed", "focus"]:
		btn.add_theme_stylebox_override(state, fsb)
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	return btn


# Small round close button floated over the top-right corner of the
# card - popup.png has no close icon baked in, so this stays a plain
# StyleBoxFlat circle like before, just without the wood header bar
# behind it.
func _build_close_button(card: Control):
	var close_btn = Button.new()
	close_btn.text = "X"
	close_btn.position = Vector2(card_w - 52.0, 14.0)
	close_btn.size = Vector2(38, 38)
	close_btn.focus_mode = Control.FOCUS_NONE
	var csb = StyleBoxFlat.new()
	csb.bg_color = Color(0.85, 0.25, 0.2)
	csb.set_corner_radius_all(19)
	for state in ["normal", "hover", "pressed", "focus"]:
		close_btn.add_theme_stylebox_override(state, csb)
	close_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.pressed.connect(func(): _close())
	card.add_child(close_btn)


# ---------------------------------------------------------------
# Fallback header (only used if popup.png is missing): a solid
# wood-toned strip across the top of the card with a centered title.
# The close button itself is added separately by _build_close_button
# for both the image and fallback cases.
# ---------------------------------------------------------------

func _build_header(card: Control, header_h: float, title_text: String):
	var bar = Panel.new()
	bar.position = Vector2(0, 0)
	bar.size = Vector2(card_w, header_h)
	var bar_sb = StyleBoxFlat.new()
	bar_sb.bg_color = WOOD_MID
	bar_sb.corner_radius_top_left = 24
	bar_sb.corner_radius_top_right = 24
	bar.add_theme_stylebox_override("panel", bar_sb)
	card.add_child(bar)

	var title = Label.new()
	title.text = title_text
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	bar.add_child(title)


# Tiles.png/background.png are the same pill art for both states, so
# the active tab is cued the same way the portrait picker highlights
# a pick: full brightness + a slight scale-up, while the idle tab
# dims down. Falls back to font-color swapping if a tab ended up as
# the plain Button (art missing).
func _style_tabs():
	for pair in [[tiles_tab_btn, true]]:
		var btn: BaseButton = pair[0]
		var is_active: bool = pair[1]
		if btn is TextureButton:
			btn.self_modulate = Color(1, 1, 1, 1) if is_active else Color(1, 1, 1, 0.55)
			btn.scale = Vector2(1.05, 1.05) if is_active else Vector2(1, 1)
		else:
			btn.add_theme_color_override("font_color", Color(1, 1, 1) if is_active else Color(0.4, 0.2, 0.08))
			var sb = StyleBoxFlat.new()
			sb.bg_color = TAB_ACTIVE_COLOR if is_active else TAB_IDLE_COLOR
			sb.set_corner_radius_all(16)
			for state in ["normal", "hover", "pressed", "focus"]:
				btn.add_theme_stylebox_override(state, sb)


func _switch_tab(tab: String):
	current_tab = tab
	_style_tabs()
	for c in body_holder.get_children():
		c.queue_free()
	_build_tiles_tab()


# ---------------------------------------------------------------
# Tiles tab
# ---------------------------------------------------------------

func _build_tiles_tab():
	var scroll = UiKit.make_centered_scroll(Vector2.ZERO, body_holder.size)
	body_holder.add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)
	var list = VBoxContainer.new()
	var row_w = body_holder.size.x - 32.0
	list.custom_minimum_size = Vector2(row_w, 0)
	list.add_theme_constant_override("separation", 16)
	center.add_child(list)

	for ts in GameData.TILESETS:
		list.add_child(_make_tileset_row(ts, row_w))

	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	list.add_child(spacer)


func _make_tileset_row(ts: Dictionary, row_w: float) -> Panel:
	var tileset_id = ts["id"]
	var is_selected = pending_tileset == tileset_id
	var is_ready = GameData.is_tileset_ready(tileset_id)

	# bg.png is the same 2170x725 pill as the tabs/confirm art - lock
	# the row height to that aspect so the gold capsule frame never
	# gets stretched/squashed out of shape, then just tint it per state
	# via modulate_color (selected/ready/coming-soon) without touching
	# the text/thumbnails that sit on top of it.
	var row_h = row_w * PILL_ASPECT
	var row = Panel.new()
	row.custom_minimum_size = Vector2(row_w, row_h)

	if ResourceLoader.exists(ROW_BG_IMG):
		var row_sb = StyleBoxTexture.new()
		row_sb.texture = load(ROW_BG_IMG)
		if not is_ready:
			row_sb.modulate_color = Color(1, 1, 1, 0.55)
		elif is_selected:
			row_sb.modulate_color = Color(0.72, 1.0, 0.8)
		else:
			row_sb.modulate_color = Color(1, 1, 1, 1)
		row.add_theme_stylebox_override("panel", row_sb)
	else:
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0.2, 0.55, 0.4) if is_selected else Color(1, 1, 1, 0.55)
		sb.set_corner_radius_all(18)
		sb.border_width_left = 3
		sb.border_width_top = 3
		sb.border_width_right = 3
		sb.border_width_bottom = 3
		sb.border_color = Color(1, 1, 1, 0.9) if is_selected else Color(0.6, 0.45, 0.3, 0.4)
		row.add_theme_stylebox_override("panel", sb)

	# Only 3 preview icons per row now (was 5) - fewer, slightly smaller
	# icons with real breathing room from the pill's rounded/diamond
	# ends on both sides, instead of crowding edge-to-edge. Left inset
	# bumped up (0.09 -> 0.13) because bg.png's pill shape curves
	# inward near its left tip, so the old inset still let the first
	# thumbnail's corner touch/cross that curve.
	var thumbs_left_pad = row_w * 0.13
	var thumbs_w_frac = 0.34
	var thumbs_w = row_w * thumbs_w_frac
	var thumb_sep = 8.0
	var preview_count = 3
	var thumb_sz = min(row_h * 0.42, (thumbs_w - float(preview_count - 1) * thumb_sep) / float(preview_count))
	var thumbs = HBoxContainer.new()
	thumbs.position = Vector2(thumbs_left_pad, (row_h - thumb_sz) / 2.0)
	thumbs.size = Vector2(thumbs_w, thumb_sz)
	thumbs.add_theme_constant_override("separation", int(thumb_sep))
	row.add_child(thumbs)

	var sources = GameData.get_tileset_preview_sources(tileset_id, preview_count)
	for i in range(min(preview_count, sources.size())):
		var box = Panel.new()
		box.custom_minimum_size = Vector2(thumb_sz, thumb_sz)
		var bsb = StyleBoxFlat.new()
		bsb.bg_color = Color(1, 1, 1, 0.9)
		bsb.set_corner_radius_all(10)
		box.add_theme_stylebox_override("panel", bsb)
		thumbs.add_child(box)

		var icon = TextureRect.new()
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		icon.clip_contents = true
		UiKit.load_image_source(icon, sources[i])
		box.add_child(icon)

	# Text sits right after the thumbnails and is LEFT-aligned (not
	# centered) inside its box - centering it inside a wide box left a
	# big empty gap between the thumbnails and where the text actually
	# started rendering, even though the box itself already began
	# close to the thumbnails.
	var status_x = thumbs_left_pad + thumbs_w + row_w * 0.03
	var status_w = row_w - status_x - row_w * 0.06

	# Name label + status/"Tap to select" label are put in a VBoxContainer
	# instead of two manually-positioned Labels with fixed fractional
	# heights - that old approach reserved a tall box for each label
	# (sized as a fraction of the row) and centered the text inside it,
	# which left a big visible gap between the two lines even though
	# the "block_gap" between the boxes themselves was small. A
	# VBoxContainer sizes each row to its actual text height, so only
	# the small "separation" constant shows between the two lines, and
	# ALIGNMENT_CENTER centers that tight two-line block vertically
	# next to the tile thumbnails.
	var text_col = VBoxContainer.new()
	text_col.position = Vector2(status_x, 0)
	text_col.size = Vector2(status_w, row_h)
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.add_theme_constant_override("separation", 2)
	row.add_child(text_col)

	var name_lbl = Label.new()
	name_lbl.text = ts["name"]
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	name_lbl.add_theme_font_size_override("font_size", 18)
	name_lbl.add_theme_color_override("font_color", Color(0.35, 0.2, 0.1))
	text_col.add_child(name_lbl)

	if not is_ready:
		var soon_lbl = Label.new()
		soon_lbl.text = "COMING SOON"
		soon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		soon_lbl.add_theme_font_size_override("font_size", 14)
		soon_lbl.add_theme_color_override("font_color", Color(0.5, 0.35, 0.25))
		text_col.add_child(soon_lbl)
	elif is_selected:
		var sel_lbl = Label.new()
		sel_lbl.text = "SELECTED"
		sel_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		sel_lbl.add_theme_font_size_override("font_size", 14)
		sel_lbl.add_theme_color_override("font_color", Color(0.2, 0.45, 0.28))
		text_col.add_child(sel_lbl)
	else:
		var tap_lbl = Label.new()
		tap_lbl.text = "Tap to select"
		tap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tap_lbl.add_theme_font_size_override("font_size", 14)
		tap_lbl.add_theme_color_override("font_color", Color(0.5, 0.35, 0.25))
		text_col.add_child(tap_lbl)

	if is_ready:
		var tap_btn = Button.new()
		tap_btn.flat = true
		tap_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		tap_btn.focus_mode = Control.FOCUS_NONE
		# PASS (not the Button default of STOP) so a touch-drag that
		# starts on top of this full-row button still bubbles up to
		# the ScrollContainer above and scrolls the list - taps still
		# register normally, only drag/scroll gestures were getting
		# swallowed here before.
		tap_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		tap_btn.pressed.connect(func():
			pending_tileset = tileset_id
			_switch_tab("tiles")
		)
		row.add_child(tap_btn)

	return row


# ---------------------------------------------------------------
# Background tab
# ---------------------------------------------------------------

func _build_background_tab():
	if GameData.api_backgrounds.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = "Loading backgrounds..."
		empty_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_color_override("font_color", Color(0.4, 0.2, 0.08))
		body_holder.add_child(empty_lbl)
		return

	var scroll = UiKit.make_centered_scroll(Vector2.ZERO, body_holder.size)
	body_holder.add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)

	var grid = GridContainer.new()
	grid.columns = 3
	var cell_w = (body_holder.size.x - 24.0) / 3.0
	grid.custom_minimum_size = Vector2(body_holder.size.x, 0)
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	center.add_child(grid)

	for bg in GameData.api_backgrounds:
		grid.add_child(_make_background_cell(bg, cell_w))


func _make_background_cell(bg: Dictionary, cell_w: float) -> Panel:
	var bg_id = int(bg.get("id", -1))
	var is_selected = pending_background_id == bg_id

	var cell = Panel.new()
	cell.custom_minimum_size = Vector2(cell_w, cell_w * 1.15)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.15)
	sb.set_corner_radius_all(14)
	sb.border_width_left = 4
	sb.border_width_top = 4
	sb.border_width_right = 4
	sb.border_width_bottom = 4
	sb.border_color = Color(0.95, 0.6, 0.2) if is_selected else Color(0, 0, 0, 0)
	cell.add_theme_stylebox_override("panel", sb)

	# Inset the preview image inside the cell (instead of filling it
	# edge-to-edge) so there's a bit of breathing room on the left and
	# right - and top/bottom - and the artwork never touches the
	# cell's own border.
	var icon_inset_x = cell_w * 0.09
	var icon_inset_y = cell_w * 1.15 * 0.06
	var icon = TextureRect.new()
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = icon_inset_x
	icon.offset_right = -icon_inset_x
	icon.offset_top = icon_inset_y
	icon.offset_bottom = -icon_inset_y
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon.clip_contents = true
	UiKit.load_image_source(icon, str(bg.get("image", "")))
	cell.add_child(icon)

	if is_selected:
		var check = Panel.new()
		check.size = Vector2(34, 34)
		check.position = Vector2(cell_w - 44, 10)
		var chsb = StyleBoxFlat.new()
		chsb.bg_color = Color(0.95, 0.6, 0.2)
		chsb.set_corner_radius_all(17)
		check.add_theme_stylebox_override("panel", chsb)
		cell.add_child(check)
		var check_lbl = Label.new()
		check_lbl.text = "V"
		check_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		check_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		check_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		check_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
		check.add_child(check_lbl)

	var tap_btn = Button.new()
	tap_btn.flat = true
	tap_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap_btn.focus_mode = Control.FOCUS_NONE
	# PASS so a touch-drag started on a background cell still bubbles
	# up to the ScrollContainer and scrolls, instead of being fully
	# swallowed by this full-cell button (taps still work as before).
	tap_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	tap_btn.pressed.connect(func():
		pending_background_id = bg_id
		_switch_tab("background")
	)
	cell.add_child(tap_btn)

	return cell
