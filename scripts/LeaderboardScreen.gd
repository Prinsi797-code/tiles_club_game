extends Control
# Leaderboard screen - opened from the "RANK" button on the Main Menu.
# Data comes from ApiClient.get_leaderboard() (type=month|all_time,
# scope=world|region) exactly as before; only the look + layout changed.

# ---------------------------------------------------------------
# Asset paths
# ---------------------------------------------------------------
# Same font file as the Profile screen. The second path is only a fallback.
const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf"
# Regular weight, used only for the popup's "#1 - 1030 Wisdom - 32 levels" line.
# (If this file is missing it falls back to the bold font.)
const FONT_REGULAR_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Regular.ttf"
const FONT_PATH_ALT := "res://fonts/Baloo_Bhai_2/BalooBhai2-Bold.ttf"
const BG_PATH := "res://images/backgrounds/splash.png"
const BACK_PATH := "res://images/backgrounds/backbutton.png"
const CLOSE_PATH := "res://images/backgrounds/close.png"
const POPUP_BG_PATH := "res://images/leaderboards/popupbg.png"
const IMG_AWARD := "res://images/award/"
const CROWN_TOP_PATH := "res://images/leaderboards/taj.png"
const TAB_ACTIVE_PATH := "res://images/users/tab.png"
const ROW_FIRST_PATH := "res://images/leaderboards/first.png"
const RANK_CIRCLE_PATH := "res://images/leaderboards/normal.png"
const MEDAL_PATHS := {
	1: "res://images/leaderboards/one1.png",
	2: "res://images/leaderboards/second.png",
	3: "res://images/leaderboards/thord.png",
}
var _net: NoInternetWatcher
# Layout design basis: a 390-wide phone with 16px side padding.
const DESIGN_W := 358.0
const MAX_CONTENT_W := 680.0

# ---------------------------------------------------------------
# State
# ---------------------------------------------------------------
var current_type := "month"
var current_scope := "world"

var type_btns: Dictionary = {}   # "month"/"all_time" -> Button
var scope_btns: Dictionary = {}  # "world"/"region"   -> Button

var list_container: VBoxContainer
var request_seq := 0  # guards against a slow, stale response overwriting a newer tab's list

var banner_box: Control
var _leaving := false
# While the list on screen is a saved copy (or nothing loaded), this
# repeating timer keeps asking for fresh data; it stops the moment fresh
# data arrives.
const RETRY_SECONDS := 8.0
var retry_timer: Timer

# Layout
var ui_scale := 1.0
var content_w := DESIGN_W
var view_size := Vector2(390, 844)
var inset_l := 0.0
var inset_t := 0.0
var inset_r := 0.0
var inset_b := 0.0
var ui_root: Control
var bg_rect: TextureRect
var built_size := Vector2.ZERO
var _rebuild_queued := false
var tex_cache := {}

# Last server answer, so a rebuild (rotation) can redraw without a request.
var last_loaded := false
var last_success := false
var last_data: Dictionary = {}


func _s(v: float) -> float:
	return v * ui_scale


func _fs(v: float) -> int:
	return int(round(v * ui_scale))


func _tex(path: String) -> Texture2D:
	if tex_cache.has(path):
		return tex_cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	tex_cache[path] = t
	return t


# ---------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------
func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_font()
	_build_background()
	_build_ui()

	retry_timer = Timer.new()
	retry_timer.wait_time = RETRY_SECONDS
	retry_timer.one_shot = false
	retry_timer.timeout.connect(func(): _reload(true))
	add_child(retry_timer)

	resized.connect(_on_resized)
	_fade_in()
	_reload()
	_net = NoInternetWatcher.attach(self, func(): _reload())
	#AdManager.preload_interstitial()


func _notification(what):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if player_popup != null and is_instance_valid(player_popup):
			_close_player_popup()
		else:
			_go_back()
	elif what == NOTIFICATION_PREDELETE:
		pass

func _exit_tree() -> void:
	AdManager.hide_banner("common")

func _go_back() -> void:
	if _leaving:
		return
	_leaving = true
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

func _apply_font():
	var path := FONT_PATH
	if not ResourceLoader.exists(path):
		path = FONT_PATH_ALT
	if not ResourceLoader.exists(path):
		push_warning("Leaderboard: font not found at %s - using default font." % FONT_PATH)
		return
	var th = Theme.new()
	th.default_font = load(path)
	th.default_font_size = 18
	theme = th


func _build_background():
	SkyScene.build(self, "splash", false)

# ---------------------------------------------------------------
# Responsive helpers
# ---------------------------------------------------------------
func _on_resized():
	if not is_node_ready() or size == built_size or _rebuild_queued:
		return
	_rebuild_queued = true
	_do_rebuild.call_deferred()

func _do_rebuild():
	_rebuild_queued = false
	if size.x <= 0 or size.y <= 0 or size == built_size:
		return
	_build_ui()
	if not last_loaded:
		_show_loading()

# Safe-area insets (notch, rounded corners, home indicator) converted
# from physical screen pixels into this control's coordinate space.
func _read_safe_insets(vw: float):
	inset_l = 0.0
	inset_t = 0.0
	inset_r = 0.0
	inset_b = 0.0
	if not (OS.has_feature("mobile") or OS.has_feature("ios") or OS.has_feature("android")):
		return
	var win = DisplayServer.window_get_size()
	if win.x <= 0:
		return
	var k = vw / float(win.x)
	var safe = DisplayServer.get_display_safe_area()
	var scr = DisplayServer.screen_get_size()
	inset_l = maxf(0.0, float(safe.position.x)) * k
	inset_t = maxf(0.0, float(safe.position.y)) * k
	inset_r = maxf(0.0, float(scr.x - safe.end.x)) * k
	inset_b = maxf(0.0, float(scr.y - safe.end.y)) * k


func _compute_layout():
	var vw = size.x
	var vh = size.y
	if vw <= 0.0 or vh <= 0.0:
		var vr = get_viewport_rect().size
		vw = vr.x
		vh = vr.y
	view_size = Vector2(vw, vh)
	_read_safe_insets(vw)

	var side = 16.0 + maxf(inset_l, inset_r)
	var avail = minf(vw - side * 2.0, MAX_CONTENT_W)
	var by_w = avail / DESIGN_W
	var by_h = maxf(vh / 700.0, 0.6)   # short (landscape) screens scale down
	ui_scale = clampf(minf(by_w, by_h), 0.6, 1.9)
	# Keep the column at its designed proportions so card art never distorts.
	content_w = minf(avail, DESIGN_W * ui_scale)


# ---------------------------------------------------------------
# UI
# ---------------------------------------------------------------
func _build_ui():
	_close_player_popup_now()
	if ui_root != null and is_instance_valid(ui_root):
		remove_child(ui_root)
		ui_root.queue_free()

	_compute_layout()
	built_size = size
	type_btns.clear()
	scope_btns.clear()

	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui_root)

	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side_px = int((view_size.x - content_w) / 2.0)
	
	var banner_h := _s(56)
	var show_bn: bool = RemoteConfig.get_flag("common_show_banner")
	var bottom_reserve := (banner_h + _s(6)) if show_bn else 0.0

	margin.add_theme_constant_override("margin_left", side_px)
	margin.add_theme_constant_override("margin_right", side_px)
	margin.add_theme_constant_override("margin_top", int(maxf(inset_t, _s(24.0)) + _s(61)))
	margin.add_theme_constant_override("margin_bottom", int(inset_b + _s(12) + bottom_reserve))
	ui_root.add_child(margin)
	ui_root.add_child(_build_back_button())

	# Bottom ad container (native isi me attach hoga)
	banner_box = Control.new()
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.size = Vector2(content_w, banner_h)
	banner_box.position = Vector2(side_px, view_size.y - banner_h - inset_b - _s(6))
	ui_root.add_child(banner_box)
	#banner_box.anchor_left = 0.0
	#banner_box.anchor_right = 1.0
	#banner_box.anchor_top = 1.0
	#banner_box.anchor_bottom = 1.0
	#banner_box.offset_left = side_px
	#banner_box.offset_right = -side_px
	#banner_box.offset_top = -(banner_h + inset_b)
	#banner_box.offset_bottom = -inset_b
	#ui_root.add_child(banner_box)
	
	#margin.add_theme_constant_override("margin_top", int(maxf(inset_t, _s(24.0)) + _s(61)))
	#margin.add_theme_constant_override("margin_bottom", int(inset_b + _s(12)))
	#ui_root.add_child(margin)
	#ui_root.add_child(_build_back_button())

	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation", _fs(24))
	margin.add_child(col)

	col.add_child(_build_header())
	col.add_child(_build_tabs())

	# ---------- List (takes all remaining height) ----------
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER   # <-- scrollbar hide, touch scroll chalta rahega
	col.add_child(scroll)

	var list_margin = MarginContainer.new()
	list_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_margin.add_theme_constant_override("margin_left", 4)
	list_margin.add_theme_constant_override("margin_right", 4)
	list_margin.add_theme_constant_override("margin_top", 2)
	list_margin.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(list_margin)

	list_container = VBoxContainer.new()
	list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_container.add_theme_constant_override("separation", _fs(10))
	list_margin.add_child(list_container)

	_refresh_tab_styles()

	if last_loaded:
		_populate()
		
	if show_bn:
		_show_bottom_ad.call_deferred()

func _show_bottom_ad() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(banner_box):
		return
	banner_box.size = Vector2(content_w, _s(64))
	banner_box.position = Vector2(
		(view_size.x - content_w) / 2.0,
		view_size.y - banner_box.size.y - inset_b - _s(6))
	AdManager.show_banner("common", banner_box)
		
func _build_header() -> Control:
	var crown_w = _s(120)
	var crown_h = crown_w * 512.0 / 1178.0
	var title_h = _s(40)
	var sub_h = _s(22)

	var header = Control.new()
	header.custom_minimum_size = Vector2(content_w, crown_h + title_h + sub_h + _s(8))
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var crown = TextureRect.new()
	crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crown.texture = _tex(CROWN_TOP_PATH)
	crown.size = Vector2(crown_w, crown_h)
	crown.position = Vector2((content_w - crown_w) / 2.0, 0)
	crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(crown)

	var title = Label.new()
	title.text = "Leaderboards"
	title.position = Vector2(0, crown_h)
	title.size = Vector2(content_w, title_h)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", _fs(28))
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	title.add_theme_color_override("font_outline_color", Color(0.12, 0.33, 0.62))
	title.add_theme_constant_override("outline_size", _fs(6))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(title)

	var sub = Label.new()
	sub.text = "See how you rank around the world"
	sub.position = Vector2(0, crown_h + title_h - _s(4))
	sub.size = Vector2(content_w, sub_h)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", _fs(14))
	sub.add_theme_color_override("font_color", Color(1, 1, 1))
	sub.add_theme_color_override("font_outline_color", Color(0.12, 0.33, 0.62, 0.9))
	sub.add_theme_constant_override("outline_size", _fs(4))
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(sub)

	return header


# Back button lives on its own (not inside the column), pinned to the top-left
# so it stays put while the crown / title / tabs sit lower.
# Shop screen jaisa hi: screen ke left edge par, same size aur same top.
func _build_back_button() -> Control:
	var back_btn = UiKit.make_image_button(
		Vector2(20.0 + inset_l, UiKit.HEADER_TOP), 96.0, BACK_PATH, "<")
	back_btn.pressed.connect(_go_back)
	return back_btn
	
func _build_tabs() -> Control:
	var gap = _s(6)
	var tab_w = (content_w - gap * 3.0) / 4.0
	# tab.png is ~2.15 : 1, so this height keeps the art undistorted.
	var tab_h = tab_w / 2.15

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", int(gap))
	row.custom_minimum_size = Vector2(content_w, tab_h)

	type_btns["month"] = _make_tab_button("This Month", tab_h)
	type_btns["month"].pressed.connect(func(): _set_type("month"))
	row.add_child(type_btns["month"])

	type_btns["all_time"] = _make_tab_button("All Time", tab_h)
	type_btns["all_time"].pressed.connect(func(): _set_type("all_time"))
	row.add_child(type_btns["all_time"])

	var region_label = GameData.country_name if GameData.country_name != "" else "Region"
	scope_btns["region"] = _make_tab_button(region_label, tab_h)
	scope_btns["region"].pressed.connect(func(): _set_scope("region"))
	row.add_child(scope_btns["region"])

	scope_btns["world"] = _make_tab_button("World", tab_h)
	scope_btns["world"].pressed.connect(func(): _set_scope("world"))
	row.add_child(scope_btns["world"])

	return row


func _make_tab_button(txt: String, h: float) -> Button:
	var b = Button.new()
	b.text = txt
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", _fs(14))
	return b


func _refresh_tab_styles():
	if type_btns.is_empty():
		return
	_style_tab(type_btns["month"], current_type == "month")
	_style_tab(type_btns["all_time"], current_type == "all_time")
	_style_tab(scope_btns["world"], current_scope == "world")
	_style_tab(scope_btns["region"], current_scope == "region")


func _style_tab(b: Button, active: bool):
	var sb: StyleBox
	var active_tex = _tex(TAB_ACTIVE_PATH)
	if active and active_tex != null:
		var t = StyleBoxTexture.new()
		t.texture = active_tex
		sb = t
	else:
		var f = StyleBoxFlat.new()
		f.bg_color = Color(0.4, 0.75, 0.15) if active else Color(1, 1, 1, 0.9)
		f.set_corner_radius_all(int(b.custom_minimum_size.y))
		f.set_border_width_all(2)
		f.border_color = Color(0.7, 0.9, 0.35) if active else Color(0.82, 0.9, 0.97)
		sb = f
	sb.content_margin_left = _s(6)
	sb.content_margin_right = _s(6)
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0

	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	var fc = Color(1, 1, 1) if active else Color(0.25, 0.4, 0.58)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, fc)
	b.add_theme_color_override("font_outline_color", Color(0.22, 0.42, 0.04))
	b.add_theme_constant_override("outline_size", _fs(3) if active else 0)


func _set_type(t: String):
	if current_type == t:
		return
	current_type = t
	_refresh_tab_styles()
	_reload()


func _set_scope(s: String):
	if current_scope == s:
		return
	current_scope = s
	_refresh_tab_styles()
	_reload()


# ---------------------------------------------------------------
# Loading
# ---------------------------------------------------------------
func _clear_list():
	for c in list_container.get_children():
		list_container.remove_child(c)
		c.queue_free()


func _show_loading():
	_clear_list()
	list_container.add_child(_note_label("Loading...", 20, true))


# silent = a background retry: keep whatever is on screen instead of
# flashing "Loading..." over it.
func _reload(silent: bool = false):
	request_seq += 1
	var my_seq = request_seq

	if not silent:
		last_loaded = false
		_show_loading()

	var type_at_request = current_type
	var scope_at_request = current_scope
	var country = GameData.country_code if GameData.country_code != "" else "IN"

	ApiClient.get_leaderboard(type_at_request, scope_at_request, country, func(success, data, err):
		# A newer tab switch may have already fired another request -
		# ignore this one if it's not the latest.
		if my_seq != request_seq or not is_instance_valid(self):
			return
		# A background retry already shows the saved copy - only a real,
		# fresh answer is worth redrawing for.
		if silent and success and bool(data.get("_from_cache", false)):
			return
		# Keep the real error text (server message / network error) so
		# the screen can show WHY it failed instead of a vague message.
		if not success:
			data["_error"] = str(err)
		_on_leaderboard_loaded(success, data)
	)


func _set_refresh_pending(pending: bool):
	if retry_timer == null:
		return
	if pending and retry_timer.is_stopped():
		retry_timer.start()
	elif not pending:
		retry_timer.stop()


func _note_label(txt: String, font_px: int = 16, strong: bool = false) -> Label:
	var lbl = Label.new()
	lbl.text = txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", _fs(font_px))
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1.0 if strong else 0.92))
	lbl.add_theme_color_override("font_outline_color", Color(0.12, 0.33, 0.62, 0.9))
	lbl.add_theme_constant_override("outline_size", _fs(5))
	return lbl


func _on_leaderboard_loaded(success: bool, data: Dictionary):
	last_loaded = true
	if not success and str(data.get("_error", "")).begins_with("network error"):
		if _net != null:
			_net.check_now()
	last_success = success
	last_data = data

	if success:
		# Fresh data from the server -> nothing left to retry.
		_set_refresh_pending(bool(data.get("_from_cache", false)))
	else:
		# Nothing saved and no connection: say so, and keep retrying.
		_set_refresh_pending(true)
	_populate()


# Draws whatever last_success / last_data hold (also used after a rebuild).
func _populate():
	_clear_list()

	if not last_success:
		var msg = "No connection.\nRankings will load as soon as you're back online."
		var e = str(last_data.get("_error", ""))
		# Real network problems keep the friendly message; anything else
		# (validation error, server error, bad response) shows its reason.
		if e != "" and e != "api_disabled" and not e.begins_with("network error"):
			msg = "Could not load rankings.\n" + e.left(140)
		list_container.add_child(_note_label(msg))
		return

	var data = last_data
	var from_cache = bool(data.get("_from_cache", false))
	var is_local = str(data.get("_source", "")) == "local"

	var rows: Array = data.get("leaderboard", [])
	if rows.is_empty():
		list_container.add_child(_note_label("No scores yet.", 20, true))
	else:
		for row in rows:
			list_container.add_child(_make_row(row))

	if from_cache:
		list_container.add_child(_note_label("Showing saved rankings. They refresh automatically when you're back online."))
	elif is_local:
		list_container.add_child(_note_label("Global rankings are coming soon. This shows your own progress."))


# True for the signed-in player's own row: either the local board flags
# it (row["is_me"]) or its user id matches the logged-in user.
func _is_me(row: Dictionary, row_user_id: int) -> bool:
	return bool(row.get("is_me", false)) or (row_user_id >= 0 and row_user_id == GameData.user_id)


# ---------------------------------------------------------------
# Rows
# ---------------------------------------------------------------
# Each row shows rank badge / avatar (+ best crown) / name + monthly
# Daily-Challenge trophies / points. Trophies: gold art for a month the
# player cleared in full, grey for one they didn't. They come from the
# row's own "awards" field, or - for your own row - GameData.
const AWARD_STRIP_MAX := 6


func _make_row(row: Dictionary) -> Control:
	var points = row.get("wisdom_points", row.get("total_points", 0))
	var rank = int(row.get("rank", 0))
	var nickname = str(row.get("nickname", "Player"))
	var portrait_id = GameData.normalize_portrait(str(row.get("portrait", "")))
	var row_user_id = int(row.get("user_id", row.get("id", -1)))
	var is_me = _is_me(row, row_user_id)

	var row_h = content_w / 4.5
	var first_tex = _tex(ROW_FIRST_PATH)
	var gold = rank == 1 and first_tex != null

	# ---------- Card ----------
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, row_h)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var sb: StyleBox
	if gold:
		var t = StyleBoxTexture.new()
		t.texture = first_tex
		sb = t
	else:
		var f = StyleBoxFlat.new()
		f.bg_color = Color(1, 1, 1, 0.95)
		f.set_corner_radius_all(int(row_h * 0.3))
		f.set_border_width_all(3 if is_me else 2)
		f.border_color = Color(0.5, 0.78, 0.15) if is_me else Color(0.8, 0.88, 0.97)
		f.shadow_color = Color(0, 0, 0, 0.15)
		f.shadow_size = 4
		sb = f
	sb.content_margin_left = _s(14)
	sb.content_margin_right = _s(14)
	sb.content_margin_top = _s(6)
	sb.content_margin_bottom = _s(6)
	panel.add_theme_stylebox_override("panel", sb)

	# The whole card is tappable - opens the player detail popup.
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var tap_state := {"down": false, "pos": Vector2.ZERO}   # Dictionary: lambda me change save rehta hai
	panel.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				tap_state["down"] = true
				tap_state["pos"] = ev.global_position
			elif tap_state["down"]:
				tap_state["down"] = false
				if ev.global_position.distance_to(tap_state["pos"]) < _s(12.0):
					_on_row_tapped(row)
	)

	var hbox = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", _fs(8))
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hbox)

	# ---------- Rank badge: medal for 1-3, round number badge for 4+ ----------
	var badge_w = _s(40)
	var badge = Control.new()
	badge.custom_minimum_size = Vector2(badge_w, _s(46))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(badge)

	var badge_img = TextureRect.new()
	badge_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	badge_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if MEDAL_PATHS.has(rank):
		badge_img.texture = _tex(MEDAL_PATHS[rank])
		badge.add_child(badge_img)
	else:
		badge_img.texture = _tex(RANK_CIRCLE_PATH)
		badge.add_child(badge_img)
		var num = Label.new()
		num.text = str(rank)
		num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.add_theme_font_size_override("font_size", _fs(18 if rank < 100 else 13))
		num.add_theme_color_override("font_color", Color(0.25, 0.35, 0.55))
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(num)

	# ---------- Avatar with the player's crown perched on top ----------
	var av = _s(50)
	var crown_room = 0.0
	var avatar_holder = Control.new()
	avatar_holder.custom_minimum_size = Vector2(av, av + crown_room)
	avatar_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Plain portrait art only - no ring / round frame behind it.
	var avatar_path = GameData.get_portrait_image_path(portrait_id)
	var avatar_tex = _tex(avatar_path) if GameData.is_portrait_ready(portrait_id) else null
	if avatar_tex != null:
		var pic = TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture = avatar_tex
		pic.position = Vector2(0, crown_room)
		pic.size = Vector2(av, av)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		avatar_holder.add_child(pic)
	else:
		# No portrait art yet: simple coloured circle with the initial.
		var dot = Panel.new()
		dot.position = Vector2(0, crown_room)
		dot.size = Vector2(av, av)
		var dsb = StyleBoxFlat.new()
		dsb.bg_color = Color(0.3, 0.55, 0.9)
		dsb.set_corner_radius_all(int(av / 2.0))
		dot.add_theme_stylebox_override("panel", dsb)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		avatar_holder.add_child(dot)
		var initial = Label.new()
		initial.text = nickname.substr(0, 1).to_upper() if nickname != "" else "P"
		initial.position = dot.position
		initial.size = dot.size
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		initial.add_theme_font_size_override("font_size", _fs(22))
		initial.add_theme_color_override("font_color", Color(1, 1, 1))
		initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
		avatar_holder.add_child(initial)

	var crown_id = _row_crown(row, row_user_id)
	if false:
		var crown_path = GameData.crown_image_path(crown_id)
		var crown_tex = _tex(crown_path)
		if crown_tex != null:
			var cw = _s(26)
			var crown = TextureRect.new()
			crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			crown.texture = crown_tex
			crown.size = Vector2(cw, cw * 0.7)
			crown.position = Vector2(av / 2.0 - cw / 2.0, _s(-4))
			crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
			avatar_holder.add_child(crown)
	hbox.add_child(avatar_holder)

	# ---------- Name + award strip stacked ----------
	var name_col = VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_col.add_theme_constant_override("separation", 0)
	name_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(name_col)

	var name_lbl = Label.new()
	name_lbl.text = nickname
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.custom_minimum_size = Vector2(0, 0)
	name_lbl.add_theme_font_size_override("font_size", _fs(18))
	name_lbl.add_theme_color_override("font_color", Color(0.3, 0.18, 0.05) if gold else Color(0.2, 0.26, 0.42))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(name_lbl)

	# Only as many trophies as actually fit next to the points pill.
	var icon_sz = _s(20)
	var icon_gap = _s(3)
	var pill_reserve = _s(74)
	var used = _s(28) + badge_w + av + pill_reserve + _s(8) * 3.0
	var fit = int(floor((content_w - used) / (icon_sz + icon_gap)))
	var max_icons = clampi(fit, 0, AWARD_STRIP_MAX)

	var awards = _row_awards(row, row_user_id)
	if not awards.is_empty() and max_icons > 0:
		var strip = HBoxContainer.new()
		strip.add_theme_constant_override("separation", int(icon_gap))
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shown = 0
		for entry in awards:
			if shown >= max_icons:
				break
			var icon = TextureRect.new()
			icon.custom_minimum_size = Vector2(icon_sz, icon_sz)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.tooltip_text = str(entry["key"])
			icon.texture = _tex(IMG_AWARD + "award%d.png" % int(entry["month"]))
			strip.add_child(icon)
			shown += 1
		name_col.add_child(strip)

	# ---------- Points pill ----------
	var pill = PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.custom_minimum_size = Vector2(_s(58), _s(32))
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb = StyleBoxFlat.new()
	psb.bg_color = Color(1.0, 0.76, 0.34) if gold else Color(0.86, 0.9, 0.97)
	psb.set_corner_radius_all(_fs(16))
	psb.content_margin_left = _s(10)
	psb.content_margin_right = _s(10)
	psb.content_margin_top = _s(2)
	psb.content_margin_bottom = _s(2)
	pill.add_theme_stylebox_override("panel", psb)

	var points_lbl = Label.new()
	points_lbl.text = str(points)
	points_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	points_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	points_lbl.add_theme_font_size_override("font_size", _fs(18))
	points_lbl.add_theme_color_override("font_color", Color(0.45, 0.25, 0.02) if gold else Color(0.2, 0.26, 0.42))
	points_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(points_lbl)
	hbox.add_child(pill)

	return panel


# Best crown for a listed player. Uses the crown the backend names if
# it sends one, otherwise derives it from their completed-level count
# against the same milestone table the rest of the app uses.
func _row_crown(row: Dictionary, row_user_id: int) -> String:
	var explicit = str(row.get("crown", ""))
	if explicit != "":
		return explicit
	if _is_me(row, row_user_id):
		return GameData.get_current_crown()
	var done = int(row.get("levels_completed", 0))
	var best := ""
	for c in GameData.CROWNS:
		if done >= int(c["level"]):
			best = str(c["id"])
	return best


# The months to draw trophies for, newest first. Each entry is
# {month: 1-12, unlocked: bool, key: "YYYY-MM"}.
# Preferred source is the row's own "awards" list from the backend:
#   "awards": [{"month": "2026-09", "unlocked": true}, ...]
# For the signed-in player we already hold the same data locally.
func _row_awards(row: Dictionary, row_user_id: int) -> Array:
	var out := []
	var raw = row.get("awards", null)

	if typeof(raw) == TYPE_ARRAY and not raw.is_empty():
		for a in raw:
			if typeof(a) != TYPE_DICTIONARY:
				continue
			var key = str(a.get("month", ""))
			var parts = key.split("-")
			if parts.size() < 2:
				continue
			out.append({
				"month": int(parts[1]),
				"unlocked": bool(a.get("unlocked", a.get("completed", false))),
				"key": key,
			})
	elif _is_me(row, row_user_id):
		var now = Time.get_date_dict_from_system()
		for m in range(1, int(now["month"]) + 1):
			var key2 = GameData.month_key(int(now["year"]), m)
			out.append({
				"month": m,
				"unlocked": GameData.is_month_award_unlocked(int(now["year"]), m),
				"key": key2,
			})

	# Only trophies the player really earned - nothing for missed months.
	out = out.filter(func(e): return bool(e["unlocked"]))
	out.reverse()   # newest month first
	if out.size() > AWARD_STRIP_MAX:
		out = out.slice(0, AWARD_STRIP_MAX)
	return out


# ---------------------------------------------------------------
# Player detail popup
# ---------------------------------------------------------------
# Tapping any row opens this: that player's name, every crown they've
# earned (from completed levels vs GameData.CROWNS) and every monthly
# Daily-Challenge trophy - gold for a month cleared in full, grey if not.
# Awards are pulled fresh from GET /api/user/{id}/awards when the API is
# on; otherwise the row's own data (or local state for your own row).
var player_popup: Control = null


# True if at least one entry in an awards list is earned.
func _any_award_earned(awards: Array) -> bool:
	for a in awards:
		if bool(a.get("unlocked", false)):
			return true
	return false


# Row tap: the popup opens ONLY if the player has earned at least 1 award.
# 1) Check the data we already have (row's own "awards", or local state for
#    your own row).
# 2) If the row carries no awards info, ask the server and open the popup
#    only when it reports at least one earned award.
# No award -> nothing happens.
func _on_row_tapped(row: Dictionary):
	var row_user_id = int(row.get("user_id", row.get("id", -1)))

	if _any_award_earned(_popup_awards_seed(row, row_user_id)):
		_open_player_popup(row)
		return

	var has_awards_field = typeof(row.get("awards", null)) == TYPE_ARRAY
	if has_awards_field or _is_me(row, row_user_id):
		return   # we already know this player has no awards

	if ApiClient.API_ENABLED and row_user_id >= 0:
		var year = int(Time.get_date_dict_from_system()["year"])
		ApiClient.get_user_awards(row_user_id, year, func(success, data, _err):
			if not success or not is_instance_valid(self):
				return
			var raw = data.get("awards", [])
			if typeof(raw) != TYPE_ARRAY:
				return
			for a in raw:
				if typeof(a) == TYPE_DICTIONARY and bool(a.get("unlocked", a.get("completed", false))):
					_open_player_popup(row)
					return
		)


func _open_player_popup(row: Dictionary):
	_close_player_popup_now()

	var vw = view_size.x
	var vh = view_size.y

	player_popup = Control.new()
	player_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player_popup.z_index = 4096
	add_child(player_popup)

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	player_popup.add_child(dim)

	var close_anywhere = Button.new()
	close_anywhere.flat = true
	close_anywhere.focus_mode = Control.FOCUS_NONE
	close_anywhere.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	close_anywhere.pressed.connect(_close_player_popup)
	dim.add_child(close_anywhere)

	# ---------- Card size: follows popupbg.png's own proportions ----------
	var av = _s(88)                                   # avatar sticks out above the card
	var area_h = vh - inset_t - inset_b - av * 0.5 - _s(40)
	var card_w = minf(maxf(content_w, 320.0), vw - 24.0)
	var card_h = clampf(area_h, 300.0, _s(720))
	var bg_tex = _tex(POPUP_BG_PATH)
	if bg_tex != null and bg_tex.get_width() > 0:
		var asp = float(bg_tex.get_height()) / float(bg_tex.get_width())
		card_h = card_w * asp
		if card_h > area_h:                           # too tall: shrink, keep proportions
			card_h = area_h
			card_w = card_h / asp

	var card = Control.new()
	card.size = Vector2(card_w, card_h)
	card.position = Vector2(
		(vw - card_w) / 2.0,
		inset_t + av * 0.5 + (area_h - card_h) / 2.0 + _s(20))
	player_popup.add_child(card)

	# Background art. (No custom drawn panel any more - only popupbg.png;
	# the plain flat card below is just a safety net if the file is missing.)
	if bg_tex != null:
		var bg = TextureRect.new()
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.texture = bg_tex
		bg.size = Vector2(card_w, card_h)
		bg.mouse_filter = Control.MOUSE_FILTER_STOP   # taps on the card don't close it
		card.add_child(bg)
	else:
		var fb = Panel.new()
		fb.size = Vector2(card_w, card_h)
		var fsb = StyleBoxFlat.new()
		fsb.bg_color = Color(0.99, 0.95, 0.88)
		fsb.set_corner_radius_all(_fs(28))
		fb.add_theme_stylebox_override("panel", fsb)
		card.add_child(fb)

	var nickname = str(row.get("nickname", "Player"))
	var row_user_id = int(row.get("user_id", row.get("id", -1)))
	# Same normalisation as the list rows (server may send "icon1.png" or a URL).
	var portrait_id = GameData.normalize_portrait(str(row.get("portrait", "")))
	var levels_done = int(row.get("levels_completed", 0))
	if _is_me(row, row_user_id):
		levels_done = max(levels_done, GameData.get_levels_completed())

	var pad_x = card_w * 0.09
	var pad_bottom = card_w * 0.08

	# ---------- Avatar (plain portrait, overlapping the top edge) ----------
	var avatar_path = GameData.get_portrait_image_path(portrait_id)
	var avatar_tex = _tex(avatar_path) if GameData.is_portrait_ready(portrait_id) else null
	if avatar_tex != null:
		var pic = TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture = avatar_tex
		pic.size = Vector2(av, av)
		pic.position = Vector2((card_w - av) / 2.0, -av * 0.5)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(pic)

	# ---------- Name + stats line ----------
	var name_y = av * 0.5 + _s(6)
	var name_lbl = Label.new()
	name_lbl.text = nickname
	name_lbl.position = Vector2(pad_x, name_y)
	name_lbl.size = Vector2(card_w - pad_x * 2.0, _s(38))
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", _fs(26))
	name_lbl.add_theme_color_override("font_color", Color(0.4, 0.2, 0.05))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(name_lbl)

	var points = row.get("wisdom_points", row.get("total_points", 0))
	var sub_lbl = Label.new()
	sub_lbl.text = "#%s  -  %s Wisdom  -  %d levels" % [str(row.get("rank", "-")), str(points), levels_done]
	sub_lbl.position = Vector2(pad_x, name_y + _s(36))
	sub_lbl.size = Vector2(card_w - pad_x * 2.0, _s(26))
	sub_lbl.clip_text = true
	sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", _fs(15))
	sub_lbl.add_theme_color_override("font_color", Color(0.45, 0.3, 0.15))
	if ResourceLoader.exists(FONT_REGULAR_PATH):
		sub_lbl.add_theme_font_override("font", load(FONT_REGULAR_PATH))
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(sub_lbl)

	# ---------- Close button (top-right corner) ----------
	var close_sz = maxf(_s(40), 40.0)
	var close_pos = Vector2(card_w - close_sz * 0.85, -close_sz * 0.2)
	var close_tex = _tex(CLOSE_PATH)
	if close_tex != null:
		var close_btn = TextureButton.new()
		close_btn.ignore_texture_size = true
		close_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		close_btn.texture_normal = close_tex
		close_btn.focus_mode = Control.FOCUS_NONE
		close_btn.size = Vector2(close_sz, close_sz)
		close_btn.position = close_pos
		close_btn.pressed.connect(_close_player_popup)
		card.add_child(close_btn)
	else:
		var close_btn2 = Button.new()
		close_btn2.text = "X"
		close_btn2.size = Vector2(close_sz, close_sz)
		close_btn2.position = close_pos
		close_btn2.focus_mode = Control.FOCUS_NONE
		var xsb = StyleBoxFlat.new()
		xsb.bg_color = Color(0.85, 0.25, 0.25)
		xsb.set_corner_radius_all(int(close_sz / 2.0))
		for state in ["normal", "hover", "pressed", "focus"]:
			close_btn2.add_theme_stylebox_override(state, xsb)
		close_btn2.add_theme_color_override("font_color", Color(1, 1, 1))
		close_btn2.pressed.connect(_close_player_popup)
		card.add_child(close_btn2)

	# ---------- Scrollable body ----------
	var body_top = name_y + _s(36) + _s(26) + _s(2)
	var body_w = card_w - pad_x * 2.0
	var scroll = ScrollContainer.new()
	scroll.position = Vector2(pad_x, body_top)
	scroll.size = Vector2(body_w, maxf(0.0, card_h - body_top - pad_bottom))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Scrolling still works by touch-drag, but the scrollbar is hidden.
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	card.add_child(scroll)

	var inner_w = body_w - _s(4)
	var body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2(inner_w, 0)
	body.add_theme_constant_override("separation", _fs(10))
	scroll.add_child(body)

	# ---------- Crowns: only the ones this player has earned ----------
	var crowns := []
	for c in GameData.CROWNS:
		if levels_done >= int(c["level"]):
			crowns.append(c)

	if not crowns.is_empty():
		body.add_child(_popup_section_title("Crowns (%d/%d)" % [crowns.size(), GameData.CROWNS.size()]))
		var crown_grid = GridContainer.new()
		crown_grid.columns = 3
		crown_grid.add_theme_constant_override("h_separation", _fs(10))
		crown_grid.add_theme_constant_override("v_separation", _fs(12))
		body.add_child(crown_grid)
		var cw = (inner_w - _s(20)) / 3.0
		for c in crowns:
			crown_grid.add_child(_popup_icon_cell(
				GameData.crown_image_path(str(c["id"])),
				"%s" % str(c["name"]),
				"Rank %d" % GameData.get_crown_rank(str(c["id"])),
				cw, cw * 0.66, true
			))

	# ---------- Awards: only the months this player has earned ----------
	var year = int(Time.get_date_dict_from_system()["year"])
	var awards_section = VBoxContainer.new()
	awards_section.add_theme_constant_override("separation", _fs(8))
	awards_section.visible = false
	body.add_child(awards_section)

	var awards_title = _popup_section_title("Awards %d" % year)
	awards_section.add_child(awards_title)
	var awards_holder = VBoxContainer.new()
	awards_section.add_child(awards_holder)

	_fill_popup_awards(awards_holder, awards_section, awards_title, year, _popup_awards_seed(row, row_user_id), inner_w)

	# Try for the authoritative per-user list; redraw if it arrives.
	if ApiClient.API_ENABLED and row_user_id >= 0:
		ApiClient.get_user_awards(row_user_id, year, func(success, data, _err):
			if not success or not is_instance_valid(awards_holder):
				return
			var parsed := []
			var raw = data.get("awards", [])
			if typeof(raw) == TYPE_ARRAY:
				for a in raw:
					if typeof(a) != TYPE_DICTIONARY:
						continue
					var key = str(a.get("month", ""))
					var parts = key.split("-")
					if parts.size() < 2:
						continue
					parsed.append({
						"month": int(parts[1]),
						"unlocked": bool(a.get("unlocked", a.get("completed", false))),
					})
			if not parsed.is_empty():
				for ch in awards_holder.get_children():
					awards_holder.remove_child(ch)
					ch.queue_free()
				_fill_popup_awards(awards_holder, awards_section, awards_title, year, parsed, inner_w)
		)

	player_popup.modulate.a = 0.0
	var t = create_tween()
	t.tween_property(player_popup, "modulate:a", 1.0, 0.18)

func _popup_awards_seed(row: Dictionary, row_user_id: int) -> Array:
	var out := []
	var raw = row.get("awards", null)
	if typeof(raw) == TYPE_ARRAY and not raw.is_empty():
		for a in raw:
			if typeof(a) != TYPE_DICTIONARY:
				continue
			var parts = str(a.get("month", "")).split("-")
			if parts.size() < 2:
				continue
			out.append({"month": int(parts[1]), "unlocked": bool(a.get("unlocked", a.get("completed", false)))})
	elif _is_me(row, row_user_id):
		var now = Time.get_date_dict_from_system()
		for m in range(1, 13):
			out.append({"month": m, "unlocked": GameData.is_month_award_unlocked(int(now["year"]), m)})
	return out

func _fill_popup_awards(holder: VBoxContainer, section: Control, title_lbl: Label, year: int, awards: Array, inner_w: float):
	var earned := []
	for a in awards:
		if bool(a["unlocked"]):
			earned.append(int(a["month"]))
	earned.sort()

	if earned.is_empty():
		section.visible = false
		return
	section.visible = true
	title_lbl.text = "Awards %d (%d/12)" % [year, earned.size()]

	var gap = _s(10)
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", int(gap))
	grid.add_theme_constant_override("v_separation", _fs(12))
	holder.add_child(grid)

	var cell_w = (inner_w - gap * 2.0) / 3.0
	for m in earned:
		grid.add_child(_popup_award_cell(m, cell_w))


const MONTH_NAMES := ["January", "February", "March", "April", "May", "June",
	"July", "August", "September", "October", "November", "December"]


# One earned month: card art (month{n}.png) + trophy (award{n}.png) +
# month-name pill (monthbg.png) - same pieces the Profile > Awards tab uses.
func _popup_award_cell(month: int, w: float) -> Control:
	var h = w * 1.2
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(w, h)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg = TextureRect.new()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.texture = _tex(IMG_AWARD + "month%d.png" % month)
	bg.size = Vector2(w, h)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(bg)

	var trophy = TextureRect.new()
	trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy.texture = _tex(IMG_AWARD + "award%d.png" % month)
	trophy.position = Vector2(w * 0.12, h * 0.06)
	trophy.size = Vector2(w * 0.76, h * 0.58)
	trophy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(trophy)

	var pill_w = w * 0.84
	var pill_h = maxf(_s(22), pill_w * (512.0 / 1844.0) * 1.15)
	var pill_pos = Vector2((w - pill_w) / 2.0, h - pill_h - h * 0.08)
	var pill = TextureRect.new()
	pill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pill.stretch_mode = TextureRect.STRETCH_SCALE
	pill.texture = _tex(IMG_AWARD + "monthbg.png")
	pill.position = pill_pos
	pill.size = Vector2(pill_w, pill_h)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(pill)

	var lbl = Label.new()
	lbl.text = MONTH_NAMES[clampi(month, 1, 12) - 1]
	lbl.position = pill_pos
	lbl.size = Vector2(pill_w, pill_h)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", clampi(int(w * 0.115), 10, 24))
	lbl.add_theme_color_override("font_color", Color(0.45, 0.3, 0.18))
	cell.add_child(lbl)
	return cell


func _popup_section_title(txt: String) -> Label:
	var lbl = Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", _fs(20))
	lbl.add_theme_color_override("font_color", Color(0.55, 0.32, 0.06))
	return lbl


func _popup_empty_label(txt: String) -> Label:
	var lbl = Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", _fs(16))
	lbl.add_theme_color_override("font_color", Color(0.45, 0.4, 0.35))
	return lbl


func _popup_icon_cell(image_path: String, title: String, sub: String, w: float, h: float, bright: bool) -> Control:
	var box = VBoxContainer.new()
	box.custom_minimum_size = Vector2(w, 0)
	box.add_theme_constant_override("separation", 2)

	var icon = TextureRect.new()
	# expand_mode before texture - see the note on the row crown above.
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(w, h)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = _tex(image_path)
	icon.modulate = Color(1, 1, 1, 1) if bright else Color(1, 1, 1, 0.55)
	box.add_child(icon)

	var lbl = Label.new()
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size = Vector2(w, 0)
	lbl.add_theme_font_size_override("font_size", _fs(14))
	lbl.add_theme_color_override("font_color", Color("#743D1B") if bright else Color(0.45, 0.4, 0.35))
	box.add_child(lbl)

	if sub != "":
		var sub_lbl = Label.new()
		sub_lbl.text = sub
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.add_theme_font_size_override("font_size", _fs(12))
		sub_lbl.add_theme_color_override("font_color", Color(0, 0, 0))
		box.add_child(sub_lbl)

	return box


func _close_player_popup():
	if player_popup == null or not is_instance_valid(player_popup):
		return
	var p = player_popup
	player_popup = null
	var t = create_tween()
	t.tween_property(p, "modulate:a", 0.0, 0.14)
	t.finished.connect(func(): p.queue_free())

func _close_player_popup_now():
	if player_popup != null and is_instance_valid(player_popup):
		remove_child(player_popup)
		player_popup.queue_free()
	player_popup = null
