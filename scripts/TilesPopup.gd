class_name TilesPopup
extends Control
# "Edit Tileset" popup - opened on top of SettingsPopup (Settings ->
# "Edit Tileset" row).
#
# Card art is res://images/backgrounds/tilespopup.png: an orange
# "Edit Tileset" banner + crown on a plain cream body, drawn as a 3-slice
# card (UiKit.make_sliced_card) so its height follows the content.
#
# Each tileset is a row: 2 preview tiles + name. The row border is
# #E9DABD while the tileset is NOT the active one and #743D1B (with a green
# tick) for the active one. Tapping a row only changes the pending choice;
# the green Confirm button at the bottom applies it, closes the popup and
# reloads the current scene so the new tiles show up everywhere.

const FONT_BOLD := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf"

const POPUP_BG_IMG := "res://images/backgrounds/tilespopup.png"   # 285x512
const TOP_FRAC := 118.0 / 512.0
const BOTTOM_FRAC := 30.0 / 512.0


const HEADER_IMG := "res://images/backgrounds/edittile.png" 
const HEADER_ASPECT := 572.0 / 1128.0
const CARD_BG := Color("FBEBD1")
const HEADER_W_FRAC := 0.95    
const HEADER_UP_FRAC := 0.75     
const MAX_W_BY_H := 0.50       # Settings wale jaisa hi
const CLOSE_SIZE_FRAC := 0.14  # Settings wale jaisa hi
const WIDTH_BOOST := 1.0       # ab Settings ke barabar rakhna hai
const HEADER_X_OFFSET := 0.025   
const HEADER_LIFT := 0.0      

const CLOSE_IMG := "res://images/backgrounds/close.png"
const LEVEL_BTN_IMG := "res://images/backgrounds/level.png"   # 1792x512 green button
const LEVEL_BTN_ASPECT := 512.0 / 1792.0
const TICK_IMG := "res://images/backgrounds/right.png"

# Row colours: #E9DABD when inactive, #743D1B when active.
const BORDER_INACTIVE := Color("E9DABD")
const BORDER_ACTIVE := Color("743D1B")
const ROW_BG := Color("FFFBF2")
const INK := Color("743D1B")
const INK_SOFT := Color("A8754F")
const LEVEL_OUTLINE := Color("2F5E1C")   # dark green outline for the Confirm text

# ---- layout, in "reference pixels" (card is REF_W wide at u = 1) ----
const REF_W := 600.0
const PAD_TOP := 6.0
const ROW_H := 110.0
const ROW_GAP := 20.0
const MAX_VISIBLE_ROWS := 6
const GAP_TO_BUTTON := 22.0
const BTN_W := 420.0
const PAD_BOTTOM := 52.0
# X sits this many ref px above the banner bottom; raise to move it up.
const CLOSE_DROP := 75.0
const ROW_W_FRAC := 0.88

var pending_tileset: String = ""
var card_w: float
var card_h: float
var top_h: float
var u: float = 1.0

var _font: Font
var _first_build := true
var _rebuild_queued := false
var list_holder: VBoxContainer
var _pick_dialog: FileDialog
var _msg_lbl: Label
const TAP_MOVE_TOLERANCE := 14.0   # itna hila to scroll maana jayega, tap nahi
var _scroll: ScrollContainer
var _tap_down_pos := Vector2.ZERO

static func open(parent_screen: Control) -> TilesPopup:
	var popup = TilesPopup.new()
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.z_index = 10   # relative to SettingsPopup (engine max z is 4096)
	parent_screen.add_child(popup)
	return popup


func _ready():
	pending_tileset = GameData.selected_tileset
	_font = UiKit.get_popup_font()
	get_viewport().size_changed.connect(_queue_rebuild)
	modulate.a = 0.0
	_build_ui()
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.2)


func _queue_rebuild():
	if _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild():
	_rebuild_queued = false
	if not is_inside_tree():
		return
	_build_ui()


func _close():
	var t = create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.15)
	t.finished.connect(func(): queue_free())


func _confirm():
	if pending_tileset == "custom" and not GameData.is_tileset_ready("custom"):
		_show_msg("Add photos first")
		return
	GameData.selected_tileset = pending_tileset
	GameData.save_game()
	queue_free()
	get_tree().reload_current_scene()


func _visible_rows() -> int:
	return clampi(GameData.TILESETS.size(), 1, MAX_VISIBLE_ROWS)


func _list_h_ref() -> float:
	var n = _visible_rows()
	return n * ROW_H + (n - 1) * ROW_GAP


func _compute_layout():
	var vp = get_viewport_rect().size
	var w = UiKit.popup_card_width(vp)
	w = min(w, vp.y * MAX_W_BY_H)
	var card_w_base = w
	var header_h_ref = REF_W * HEADER_W_FRAC * HEADER_ASPECT
	# card ke andar header ka neeche wala hissa
	var top_ref = header_h_ref * (1.0 - HEADER_UP_FRAC) + 10.0
	var btn_h_ref = BTN_W * LEVEL_BTN_ASPECT
	var h_ref = top_ref + PAD_TOP + _list_h_ref() + GAP_TO_BUTTON + btn_h_ref + PAD_BOTTOM
	# header upar nikla hua hai, uski height bhi screen me fit honi chahiye
	var total_ref = h_ref + header_h_ref * HEADER_UP_FRAC
	var max_h = vp.y * 0.92
	if total_ref * (w / REF_W) > max_h:
		w = max_h * REF_W / total_ref
	u = w / REF_W
	card_w = card_w_base * UiKit.POPUP_SHRINK * WIDTH_BOOST
	top_h = top_ref * u
	card_h = h_ref * u

func _build_ui():
	for c in get_children():
		c.queue_free()
	_compute_layout()
	var vp = get_viewport_rect().size

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var header_w = (card_w / WIDTH_BOOST) * HEADER_W_FRAC
	var header_h = header_w * HEADER_ASPECT
	var header_up = header_h * HEADER_UP_FRAC
	var total_h = card_h + header_up

	var card = Panel.new()
	card.size = Vector2(card_w, card_h)
	card.position = Vector2((vp.x - card_w) / 2.0, (vp.y - total_h) / 2.0 + header_up)
	card.pivot_offset = Vector2(card_w / 2.0, card_h / 2.0)
	var card_sb = StyleBoxFlat.new()
	card_sb.bg_color = CARD_BG
	card_sb.set_corner_radius_all(int(round(44.0 * u)))
	card_sb.anti_aliasing = true
	card.add_theme_stylebox_override("panel", card_sb)
	card.clip_contents = false
	dim.add_child(card)

	# Header image (card ke upar, beech me)
	if ResourceLoader.exists(HEADER_IMG):
		var header = TextureRect.new()
		header.texture = load(HEADER_IMG)
		header.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		header.stretch_mode = TextureRect.STRETCH_SCALE
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.size = Vector2(header_w, header_h)
		header.position = Vector2(
	(card_w - header_w) / 2.0 + header_w * HEADER_X_OFFSET,
	-header_up - HEADER_LIFT * u
)
		card.add_child(header)
		
	if _first_build:
		_first_build = false
		card.scale = Vector2(0.85, 0.85)
		var t2 = create_tween()
		t2.tween_property(card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# ---------- Level / confirm button (bottom) ----------
	var btn_w = BTN_W * u
	var btn_h = btn_w * LEVEL_BTN_ASPECT
	var btn_y = card_h - PAD_BOTTOM * u - btn_h
	var confirm_btn = _make_level_button(btn_w, btn_h)
	confirm_btn.position = Vector2((card_w - btn_w) / 2.0, btn_y)
	card.add_child(confirm_btn)
	UiKit.add_press_bounce(confirm_btn)
	confirm_btn.pressed.connect(func(): _confirm())

	# ---------- Scrollable tileset list ----------
	var row_w = (card_w / UiKit.POPUP_SHRINK) * ROW_W_FRAC
	var list_top = top_h + PAD_TOP * u
	var list_h = btn_y - GAP_TO_BUTTON * u - list_top
	var scroll = ScrollContainer.new()
	_scroll = scroll
	scroll.position = Vector2((card_w - row_w) / 2.0, list_top)
	scroll.size = Vector2(row_w, max(0.0, list_h))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.scroll_deadzone = 8
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(scroll)

	list_holder = VBoxContainer.new()
	list_holder.custom_minimum_size = Vector2(row_w, 0)
	list_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	list_holder.add_theme_constant_override("separation", int(round(ROW_GAP * u)))
	scroll.add_child(list_holder)
	_fill_list(row_w)

	# Close (X) - added LAST so it is always on top/tappable. Same size and
	# placement helper as SettingsPopup.
	#UiKit.add_popup_close(card, card_w, top_h, u, CLOSE_DROP, func(): _close())
	var x_sz = card_w * CLOSE_SIZE_FRAC
	var x_btn = TextureButton.new()
	if ResourceLoader.exists(CLOSE_IMG):
		x_btn.texture_normal = load(CLOSE_IMG)
	x_btn.ignore_texture_size = true
	x_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	x_btn.size = Vector2(x_sz, x_sz)
	x_btn.position = Vector2(card_w - x_sz * 0.7, -x_sz * 0.45)
	x_btn.focus_mode = Control.FOCUS_NONE
	x_btn.pressed.connect(func(): _close())
	card.add_child(x_btn)
	UiKit.add_press_bounce(x_btn)

func _make_level_button(w: float, h: float) -> Button:
	var b = Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.size = Vector2(w, h)
	var empty = StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, empty)

	if ResourceLoader.exists(LEVEL_BTN_IMG):
		var bg = TextureRect.new()
		bg.texture = load(LEVEL_BTN_IMG)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bg)
	else:
		var p = Panel.new()
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color("1E78F0")
		sb.set_corner_radius_all(int(h / 2.0))
		p.add_theme_stylebox_override("panel", sb)
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(p)

	var l = Label.new()
	l.text = "Confirm"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", maxi(10, int(round(50.0 * u))))
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", LEVEL_OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, int(round(7.0 * u))))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


func _fill_list(row_w: float) -> void:
	for ts in GameData.TILESETS:
		list_holder.add_child(_make_row(ts, row_w))


func _refresh_list():
	var sv := 0
	if is_instance_valid(_scroll):
		sv = _scroll.scroll_vertical
	for c in list_holder.get_children():
		list_holder.remove_child(c)
		c.queue_free()
	_fill_list(list_holder.custom_minimum_size.x)
	if is_instance_valid(_scroll):
		_scroll.set_deferred("scroll_vertical", sv)


# ---------------------------------------------------------------
# Custom tileset: gallery picker
# ---------------------------------------------------------------
func _open_custom_picker():
	# iOS: apna GalleryPicker plugin (PHPicker) use karo
	if OS.get_name() == "iOS":
		if Engine.has_singleton("GalleryPicker"):
			var gp = Engine.get_singleton("GalleryPicker")
			if not gp.images_picked.is_connected(_on_custom_files_selected):
				gp.images_picked.connect(_on_custom_files_selected)
			gp.pick_images(GameData.CUSTOM_MAX)
		else:
			push_warning("GalleryPicker plugin not found")
			_show_msg("Gallery plugin not found")
		return

	# Android / desktop: purana FileDialog
	if _pick_dialog == null:
		_pick_dialog = FileDialog.new()
		_pick_dialog.use_native_dialog = true
		_pick_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_pick_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		_pick_dialog.title = "Select %d-%d photos" % [GameData.CUSTOM_MIN, GameData.CUSTOM_MAX]
		_pick_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images"])
		_pick_dialog.files_selected.connect(_on_custom_files_selected)
		add_child(_pick_dialog)
	_pick_dialog.popup_centered_ratio(0.9)

func _on_custom_files_selected(paths: PackedStringArray):
	if paths.size() < GameData.CUSTOM_MIN:
		_show_msg("Select at least %d photos" % GameData.CUSTOM_MIN)
		return
	_show_msg("Creating tiles...", 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var n = GameData.build_custom_tileset(paths)
	_hide_msg()
	if n < GameData.CUSTOM_MIN:
		_show_msg("Could not load photos, try different ones")
		return
	pending_tileset = "custom"
	_refresh_list()

func _show_msg(text: String, secs: float = 2.0):
	_hide_msg()
	var l = Label.new()
	l.text = text
	l.size = Vector2(size.x, 44)
	l.position = Vector2(0, size.y - 110)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	add_child(l)
	_msg_lbl = l
	if secs > 0.0:
		get_tree().create_timer(secs).timeout.connect(func():
			if is_instance_valid(l):
				l.queue_free()
		)

func _hide_msg():
	if is_instance_valid(_msg_lbl):
		_msg_lbl.queue_free()
	_msg_lbl = null
	
func _make_row(ts: Dictionary, row_w: float) -> Panel:
	var tileset_id: String = ts["id"]
	var is_custom: bool = tileset_id == "custom"
	var is_active = pending_tileset == tileset_id
	var custom_has_photos: bool = is_custom and GameData.is_tileset_ready("custom")
	# Custom hamesha tappable (photos choose karne ke liye)
	var is_ready = GameData.is_tileset_ready(tileset_id) or is_custom

	var row_h = ROW_H * u
	var row = Panel.new()
	row.custom_minimum_size = Vector2(row_w, row_h)
	row.mouse_filter = Control.MOUSE_FILTER_PASS   # <- NEW: drag scroll tak pahunche

	var sb = StyleBoxFlat.new()
	sb.bg_color = ROW_BG
	sb.border_color = BORDER_ACTIVE if is_active else BORDER_INACTIVE
	sb.set_border_width_all(maxi(2, int(round(3.0 * u))))
	sb.set_corner_radius_all(int(round(26.0 * u)))
	sb.anti_aliasing = true
	row.add_theme_stylebox_override("panel", sb)
	if not is_ready:
		row.modulate = Color(1, 1, 1, 0.55)

	# ---- two preview tiles ----
	var thumb = 78.0 * u
	var thumb_gap = 6.0 * u
	var x = 16.0 * u
	var sources = GameData.get_tileset_preview_sources(tileset_id, 2)
	for i in range(min(2, sources.size())):
		var icon = TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(x, (row_h - thumb) / 2.0)
		icon.size = Vector2(thumb, thumb)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var src: String = str(sources[i])
		if is_custom or src.begins_with("user://"):
			icon.texture = GameData.load_tile_texture(src)
		else:
			UiKit.load_image_source(icon, sources[i])
		row.add_child(icon)
		x += thumb + thumb_gap
	x += 10.0 * u

	# ---- name ----
	var tick_sz = 52.0 * u
	var name_w = row_w - x - tick_sz - 26.0 * u
	var name_lbl = Label.new()
	name_lbl.text = str(ts["name"]).capitalize()
	name_lbl.position = Vector2(x, 0)
	name_lbl.size = Vector2(name_w, row_h)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_font_override("font", _font)
	name_lbl.add_theme_font_size_override("font_size", maxi(8, int(round(33.0 * u))))
	name_lbl.add_theme_color_override("font_color", INK)
	name_lbl.add_theme_constant_override("outline_size", 0)
	name_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_lbl)

	if is_custom and not custom_has_photos:
		name_lbl.text += "\nTap to add photos"
	elif is_custom and is_active:
		name_lbl.text += "\nTap to change photos"
	elif not is_ready:
		name_lbl.text += "\nComing soon"

	# ---- green tick on the active one ----
	if is_active and ResourceLoader.exists(TICK_IMG):
		var tick = TextureRect.new()
		tick.texture = load(TICK_IMG)
		tick.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tick.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tick.position = Vector2(row_w - 18.0 * u - tick_sz, (row_h - tick_sz) / 2.0)
		tick.size = Vector2(tick_sz, tick_sz)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(tick)

	if is_ready:
		var tap_btn = Button.new()
		tap_btn.flat = true
		tap_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		tap_btn.focus_mode = Control.FOCUS_NONE
		tap_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		var empty = StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			tap_btn.add_theme_stylebox_override(state, empty)
		tap_btn.button_down.connect(func():
			_tap_down_pos = get_viewport().get_mouse_position()
		)
		tap_btn.pressed.connect(func():
			# ungli kaafi hili thi to ye scroll tha, tap nahi
			if get_viewport().get_mouse_position().distance_to(_tap_down_pos) > TAP_MOVE_TOLERANCE:
				return
			if is_custom:
				# photos nahi hain, ya already selected -> gallery kholo
				if is_active or not custom_has_photos:
					_open_custom_picker()
				else:
					pending_tileset = "custom"
					_refresh_list()
				return
			if pending_tileset == tileset_id:
				return
			pending_tileset = tileset_id
			_refresh_list()
		)
		row.add_child(tap_btn)
		
	return row
