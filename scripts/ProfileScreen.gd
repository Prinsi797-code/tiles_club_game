extends Control
# Profile / Stats screen (bottom-left button on MainMenu).
# Everything is read from / saved to the device (GameData) - no network.
#
# RESPONSIVE: every size/font below is multiplied by `u` (UI scale) and
# the content is limited on wide screens (MAX_CONTENT_ASPECT) and centered, so the same
# layout works on small iPhones, big Androids and iPads.
#
# ASSETS
#   font          : res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf (whole screen)
#   background    : backgrounds/splash.png            back : backgrounds/backbutton.png
#   tabs          : users/tab.png (active) / users/bg.png (idle)
#   tab icons     : users/stats.png, users/award.png, users/crow.png (active tab only)
#   stats banner  : users/startover.png (text baked in)
#   stats rows    : users/wisdom, levelcomplete, game, playing, daily .png
#   edit button   : backgrounds/level.png
#   awards        : award/month{n}.png (card), award/award{n}.png (trophy),
#                   award/monthbg.png (name pill), award/prev.png, award/next.png
#   edit popup    : users/inputbg, edit, left, right .png, backgrounds/right.png (tick),
#                   backgrounds/close.png, tiles/profile/editheader, editbg, conform .png
# Every lookup is guarded with ResourceLoader.exists (flat-shape fallback).

const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf"
const IMG_USERS := "res://images/users/"
const IMG_AWARD := "res://images/award/"
const IMG_BG := "res://images/backgrounds/"

const MAX_CONTENT_ASPECT := 0.62  # content width <= height * this (phones are ~0.46, so full width; iPad gets centered)
const BASE_W := 430.0          # design width (phone) that u = 1.0 maps to
const BASE_H := 880.0

const COL_TEXT_DARK := Color(0.2, 0.12, 0.35)
const COL_TEXT_SOFT := Color(0.5, 0.45, 0.62)
const COL_BROWN := Color(0.62, 0.45, 0.3)

# responsive metrics (set in _build_ui)
var u: float = 1.0       # ui scale
var cw: float = 0.0      # content width
var mx: float = 0.0      # left offset that centers the content
var side: float = 16.0   # side margin

var nickname_label: Label
var country_label: Label
var status_dot: Panel
var status_label: Label
var avatar_icon: TextureRect
var avatar_fallback_label: Label
var stat_value_labels := {}
var toast_label: Label
var _leaving := false
var ad_reserve := 0.0   # banner ke liye neeche chhodi gayi jagah
var edit_overlay: Control = null
var stats_card_bottom: float = 0.0

# ---------- Tabs (STATS / AWARDS / COLLECTION) ----------
var current_tab: String = "stats"
var tab_buttons: Dictionary = {}
var tab_icons := {
	"stats": IMG_USERS + "stats.png",
	"awards": IMG_USERS + "award.png",
	"collection": IMG_USERS + "crow.png",
}
var content_holder: Control
var content_y: float = 0.0
var awards_year: int = 0
var awards_year_label: Label
var scrim: Panel
var scrim_card_style: StyleBox
var scrim_empty_style: StyleBox
var _locked_material: ShaderMaterial = null
var _blur_material: ShaderMaterial = null

# Blur + grey + fade for trophies of months that were NOT fully completed.
const LOCKED_SHADER_CODE := """
shader_type canvas_item;
uniform float blur_px = 2.5;
uniform float gray = 0.35;
uniform float fade = 0.42;
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * blur_px;
	vec4 sum = vec4(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			sum += texture(TEXTURE, UV + vec2(float(x), float(y)) * px);
		}
	}
	vec4 c = sum / 9.0;
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, vec3(g), gray);
	c.a *= fade;
	COLOR = c;
}
"""

# Edit popup ke piche ka background blur + halka dark karta hai.
const BLUR_SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_lod = 2.5;      // bada number = zyada blur
uniform float dark = 0.30;         // 0 = andhera nahi, 1 = bilkul kala
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * pow(2.0, blur_lod);
	vec3 sum = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb * 4.0;
	sum += textureLod(screen_tex, SCREEN_UV + vec2( px.x, 0.0), blur_lod).rgb;
	sum += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, 0.0), blur_lod).rgb;
	sum += textureLod(screen_tex, SCREEN_UV + vec2(0.0,  px.y), blur_lod).rgb;
	sum += textureLod(screen_tex, SCREEN_UV + vec2(0.0, -px.y), blur_lod).rgb;
	vec3 c = sum / 8.0;
	COLOR = vec4(mix(c, vec3(0.0), dark), 1.0);
}
"""


func _ready():
	_build_ui()
	_fade_in()
	_display_stats()
	Analytics.screen("profile")
	#AdManager.preload_interstitial()
	if RemoteConfig.get_flag("common_show_banner"):
		AdManager.show_banner("common")


func _notification(what):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if edit_overlay != null:
			_close_edit_popup()
		else:
			_go_back()


func _exit_tree() -> void:
	AdManager.hide_banner("common")


func _go_back() -> void:
	if _leaving:
		return
	_leaving = true
	Analytics.track("profile_back")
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


# ---------------------------------------------------------------
# helpers
# ---------------------------------------------------------------
func _s(v: float) -> float:
	return v * u


func _fs(v: float) -> int:
	return maxi(8, int(round(v * u)))

func _flat(bg: Color, radius: int, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.set_border_width_all(bw)
		sb.border_color = border
	return sb
func _tex_rect(path: String, keep_aspect := true) -> TextureRect:
	var tr = TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if keep_aspect else TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(path):
		tr.texture = load(path)
	return tr

func _make_label(text: String, font_size: int, color: Color, pos: Vector2, sz: Vector2) -> Label:
	var l = Label.new()
	l.text = text
	l.position = pos
	l.size = sz
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l

func _make_icon_button(path: String, fallback_text: String, pos: Vector2, sz: float) -> BaseButton:
	if ResourceLoader.exists(path):
		var tb = TextureButton.new()
		tb.texture_normal = load(path)
		tb.ignore_texture_size = true
		tb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		tb.focus_mode = Control.FOCUS_NONE
		tb.position = pos
		tb.size = Vector2(sz, sz)
		return tb
	var b = Button.new()
	b.text = fallback_text
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = Vector2(sz, sz)
	return b

func _get_locked_material() -> ShaderMaterial:
	if _locked_material == null:
		var sh = Shader.new()
		sh.code = LOCKED_SHADER_CODE
		_locked_material = ShaderMaterial.new()
		_locked_material.shader = sh
	return _locked_material

func _get_blur_material() -> ShaderMaterial:
	if _blur_material == null:
		var sh = Shader.new()
		sh.code = BLUR_SHADER_CODE
		_blur_material = ShaderMaterial.new()
		_blur_material.shader = sh
	return _blur_material

func _apply_font():
	if ResourceLoader.exists(FONT_PATH):
		var th = Theme.new()
		th.default_font = load(FONT_PATH)
		theme = th


func _add_background():
	SkyScene.build(self, "splash", false)

# ---------------------------------------------------------------
# UI
# ---------------------------------------------------------------
func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_apply_font()
	_add_background()

	cw = minf(size.x, size.y * MAX_CONTENT_ASPECT)
	mx = (size.x - cw) / 2.0
	u = clampf(minf(cw / BASE_W, size.y / BASE_H), 0.7, 2.4)
	side = maxf(10.0, cw * 0.035) 
	ad_reserve = _s(90) if RemoteConfig.get_flag("common_show_banner") else 0.0
	var top = UiKit.HEADER_TOP + _s(7)

	# ---------- Header ----------
		# ---------- Header ----------
	var back_sz = _s(62)
	var back_x = mx + side
	# Plain backbutton.png only (UiKit.make_round_button adds the button.png ring).
	# Phone: pehle jaisa. iPad (content column centered): Shop jaisa, screen ke left edge par.
	var back_pos = Vector2(back_x, top)
	var back_draw_sz = back_sz
	if mx > 0.0:
		back_pos = Vector2(20.0, UiKit.HEADER_TOP)
		back_draw_sz = 96.0
	var back_btn = _make_icon_button(IMG_BG + "backbutton.png", "<", back_pos, back_draw_sz)
	back_btn.pressed.connect(_go_back)
	add_child(back_btn)

	# Avatar: plain portrait art (no round.png frame, no crown badge).
	var avatar_sz = _s(68)
	var avatar_pos = Vector2(back_x + back_sz + _s(14), top - _s(2))

	# Fallback (portrait art not ready): simple circle + initial
	avatar_fallback_label = Label.new()
	avatar_fallback_label.position = avatar_pos
	avatar_fallback_label.size = Vector2(avatar_sz, avatar_sz)
	avatar_fallback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar_fallback_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar_fallback_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_fallback_label.add_theme_font_size_override("font_size", _fs(26))
	avatar_fallback_label.add_theme_color_override("font_color", Color(1, 1, 1))
	avatar_fallback_label.add_theme_stylebox_override("normal", _flat(Color(0.3, 0.55, 0.9), int(avatar_sz / 2.0), Color(1, 0.85, 0.4, 0.95), 3))
	add_child(avatar_fallback_label)

	avatar_icon = TextureRect.new()
	avatar_icon.position = avatar_pos
	avatar_icon.size = Vector2(avatar_sz, avatar_sz)
	avatar_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(avatar_icon)

	# Name + status block: avatar ke saath vertically CENTER me.
	var name_x = avatar_pos.x + avatar_sz + _s(12)
	var name_w = mx + cw - side - name_x
	var info = VBoxContainer.new()
	info.position = Vector2(name_x, avatar_pos.y)
	info.size = Vector2(name_w, avatar_sz)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 0)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info)

	nickname_label = Label.new()
	nickname_label.custom_minimum_size = Vector2(0, _s(40))
	nickname_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nickname_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nickname_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nickname_label.add_theme_font_size_override("font_size", _fs(27))
	nickname_label.add_theme_color_override("font_color", Color(1, 1, 1))
	nickname_label.add_theme_color_override("font_outline_color", Color(0, 0.1, 0.3, 0.6))
	nickname_label.add_theme_constant_override("outline_size", _fs(5))
	info.add_child(nickname_label)

	# dot + "Online" + country: ek row me, beech ka gap chhota (auto width)
	var status_row = HBoxContainer.new()
	status_row.custom_minimum_size = Vector2(0, _s(26))
	status_row.add_theme_constant_override("separation", int(_s(8)))   # gap kam/zyada karna ho to ye number
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(status_row)

	var dot_sz = _s(12)
	status_dot = Panel.new()
	status_dot.custom_minimum_size = Vector2(dot_sz, dot_sz)
	status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dsb = StyleBoxFlat.new()
	dsb.bg_color = Color(0.3, 0.85, 0.4)
	dsb.set_corner_radius_all(int(dot_sz / 2.0))
	status_dot.add_theme_stylebox_override("panel", dsb)
	status_row.add_child(status_dot)

	status_label = Label.new()
	status_label.text = "Online"
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_label.add_theme_font_size_override("font_size", _fs(16))
	status_label.add_theme_color_override("font_color", Color(1, 1, 1))
	status_label.add_theme_color_override("font_outline_color", Color(0, 0.1, 0.3, 0.5))
	status_label.add_theme_constant_override("outline_size", _fs(3))
	status_row.add_child(status_label)

	country_label = Label.new()
	country_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	country_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	country_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	country_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	country_label.add_theme_font_size_override("font_size", _fs(16))
	country_label.add_theme_color_override("font_color", Color(1, 1, 1))
	country_label.add_theme_color_override("font_outline_color", Color(0, 0.1, 0.3, 0.5))
	country_label.add_theme_constant_override("outline_size", _fs(3))
	status_row.add_child(country_label)

	# ---------- Tab row (translucent bar holding 3 pills) ----------
	var tabs_top = top + _s(96) - _s(7)
	var tab_pad = _s(8)
	var tab_gap = _s(6)
	var tab_h = _s(52)
	var bar = Panel.new()
	bar.position = Vector2(mx + side, tabs_top)
	bar.size = Vector2(cw - side * 2.0, tab_h + tab_pad * 2.0)
	bar.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.38), int(bar.size.y / 2.0), Color(1, 1, 1, 0.55), 2))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)

	var tab_w = (bar.size.x - tab_pad * 2.0 - tab_gap * 2.0) / 3.0
	var tab_defs = [["stats", "Stats"], ["awards", "Awards"], ["collection", "Collection"]]
	for i in range(tab_defs.size()):
		var id = str(tab_defs[i][0])
		var btn = Button.new()
		btn.text = ""
		btn.position = Vector2(tab_pad + i * (tab_w + tab_gap), tab_pad)
		btn.size = Vector2(tab_w, tab_h)
		btn.focus_mode = Control.FOCUS_NONE
		btn.clip_contents = true

		# icon + text sit side by side, centered as one group
		var row = HBoxContainer.new()
		row.name = "Row"
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", int(_s(5)))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var ic = TextureRect.new()
		ic.name = "Icon"
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(_s(20), _s(20))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)

		var lb = Label.new()
		lb.name = "Text"
		lb.text = str(tab_defs[i][1])
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lb.add_theme_font_size_override("font_size", _fs(16))
		lb.add_theme_color_override("font_outline_color", Color("#3F5E2C"))
		row.add_child(lb)
		btn.pressed.connect(func():
			Analytics.track("profile_tab", {"tab": id})
			_switch_tab(id))
		bar.add_child(btn)
		tab_buttons[id] = btn

	# ---------- White rounded plate (AWARDS / COLLECTION only) ----------
	content_y = tabs_top + bar.size.y + _s(14)
	var bottom_gap = _s(24) + ad_reserve

	scrim = Panel.new()
	scrim.position = Vector2(mx + side, content_y)
	scrim.size = Vector2(cw - side * 2.0, maxf(0.0, size.y - content_y - bottom_gap))
	scrim_card_style = _flat(Color(1, 1, 1, 0.95), _fs(30))
	scrim_empty_style = StyleBoxEmpty.new()
	scrim.add_theme_stylebox_override("panel", scrim_empty_style)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	content_holder = Control.new()
	content_holder.position = Vector2(mx, content_y)
	content_holder.size = Vector2(cw, maxf(0.0, size.y - content_y - bottom_gap))
	content_holder.clip_contents = true
	add_child(content_holder)

	awards_year = Time.get_date_dict_from_system()["year"]
	_switch_tab("stats")


func _switch_tab(tab: String):
	current_tab = tab
	stat_value_labels.clear()
	for c in content_holder.get_children():
		c.queue_free()
	_style_tabs()

	var is_stats = (tab == "stats")
	if scrim != null:
		scrim.add_theme_stylebox_override("panel", scrim_empty_style if is_stats else scrim_card_style)
	# STATS leaves room for the EDIT button underneath.
		# Stats: card apni height khud decide karta hai. Awards/Collection: white plate
	# ke andar hi rehna chahiye, isliye banner ki jagah chhodkar.
	var reserve = _s(24) + ad_reserve
	content_holder.size.y = maxf(0.0, size.y - content_y - reserve)
	if scrim != null:
		var plate_top = content_y + (_stepper_area() if tab == "awards" else 0.0)
		scrim.position.y = plate_top
		scrim.size.y = maxf(0.0, size.y - plate_top - _s(24) - ad_reserve)
	if has_node("EditBtn"):
		get_node("EditBtn").visible = is_stats
	match tab:
		"awards":
			_build_awards_tab()
		"collection":
			_build_collection_tab()
		_:
			_build_stats_tab()
			_display_stats()
			_place_edit_button()


func _style_tabs():
	var active_path = IMG_USERS + "tab.png"
	var idle_path = IMG_USERS + "bg.png"
	if not ResourceLoader.exists(idle_path):
		idle_path = IMG_AWARD + "monthbg.png"  # fallback until bg.png is added
	for id in tab_buttons.keys():
		var active = id == current_tab
		var btn: Button = tab_buttons[id]
		var path = active_path if active else idle_path
		var sb: StyleBox
		if ResourceLoader.exists(path):
			var st = StyleBoxTexture.new()
			st.texture = load(path)
			sb = st
		else:
			sb = _flat(Color(0.55, 0.78, 0.2) if active else Color(1, 1, 1, 0.9), _fs(26))
		for state in ["normal", "hover", "pressed", "focus"]:
			btn.add_theme_stylebox_override(state, sb)
		# Icon is shown on the ACTIVE tab only (beside the text, not behind it).
		var ic: TextureRect = btn.get_node("Row/Icon")
		var lb: Label = btn.get_node("Row/Text")
		lb.add_theme_color_override("font_color", Color(1, 1, 1) if active else COL_BROWN)
		lb.add_theme_constant_override("outline_size", _fs(2) if active else 0)
		var ipath = str(tab_icons.get(id, ""))
		if active and ipath != "" and ResourceLoader.exists(ipath):
			ic.texture = load(ipath)
			ic.visible = true
		else:
			ic.texture = null
			ic.visible = false


# ---------------------------------------------------------------
# STATS tab : white card -> startover.png banner + 5 coloured rows
# ---------------------------------------------------------------
func _build_stats_tab():
	var pad = _s(12)
	var gap = _s(8)
	var row_h = _s(70)
	var card_w = cw - side * 2.0
	var inner_w = card_w - pad * 2.0
	var banner_h = inner_w * (512.0 / 2012.0)   # startover.png aspect

	# Edit button + banner ad ke liye jagah chhodkar, bachi hui height me card fit karo.
	var edit_h = minf(_s(230), cw * 0.6) * (512.0 / 1792.0)
	var avail_h = size.y - content_y - edit_h - _s(22) - _s(16) - ad_reserve
	var fixed_h = pad * 2.0 + banner_h + _s(10) + gap * 4.0
	row_h = clampf((avail_h - fixed_h) / 5.0, _s(48), _s(70))

	var card_h = pad + banner_h + _s(10) + row_h * 5.0 + gap * 4.0 + pad
	var card = Panel.new()
	card.position = Vector2(side, 0)
	card.size = Vector2(card_w, card_h)
	card.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.95), _fs(28)))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_holder.add_child(card)
	stats_card_bottom = card_h

	# ----- banner (startover.png) -----
	var banner_path = IMG_USERS + "startover.png"
	if ResourceLoader.exists(banner_path):
		var banner = _tex_rect(banner_path, false)
		banner.position = Vector2(pad, pad)
		banner.size = Vector2(inner_w, banner_h)
		card.add_child(banner)
	else:
		var bp = Panel.new()
		bp.position = Vector2(pad, pad)
		bp.size = Vector2(inner_w, banner_h)
		bp.add_theme_stylebox_override("panel", _flat(Color(0.86, 0.93, 1.0), _fs(20)))
		bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(bp)
		bp.add_child(_make_label("Stats Overview", _fs(24), COL_TEXT_DARK, Vector2(_s(16), 0), Vector2(inner_w - _s(32), banner_h)))

	# ----- rows -----
	var rows = [
		{"key": "wisdom", "title": "Wisdom", "sub": "Your highest wisdom level", "icon": "wisdom.png", "text": Color("#2C0874"),
			"bg": Color(0.93, 0.9, 1.0), "line": Color(0.55, 0.35, 0.9), "pill": Color(0.8, 0.76, 0.97)},
		{"key": "levels_completed", "title": "Levels completed", "sub": "Total levels you've finished", "icon": "levelcomplete.png", "text": Color("#743D1B"),
			"bg": Color(1.0, 0.96, 0.86), "line": Color(1.0, 0.75, 0.3), "pill": Color(1.0, 0.9, 0.68)},
		{"key": "games_played", "title": "Games played", "sub": "Total games you've played", "icon": "game.png", "text": Color("#1B3074"),
			"bg": Color(0.88, 0.94, 1.0), "line": Color(0.4, 0.65, 1.0), "pill": Color(0.74, 0.86, 1.0)},
		{"key": "playing_since", "title": "Playing since", "sub": "Your journey start date", "icon": "playing.png", "text": Color("#6C2222"),
			"bg": Color(1.0, 0.9, 0.9), "line": Color(0.95, 0.45, 0.45), "pill": Color(1.0, 0.77, 0.77)},
		{"key": "daily_challenges", "title": "Daily challenges", "sub": "Challenges you've completed", "icon": "daily.png", "text": Color("#1B3074"),
			"bg": Color(0.88, 0.97, 0.9), "line": Color(0.4, 0.75, 0.5), "pill": Color(0.73, 0.9, 0.77)},
	]
	var y = pad + banner_h + _s(10)
	for r in rows:
		_make_stat_row(card, r, Vector2(pad, y), Vector2(inner_w, row_h))
		y += row_h + gap


func _make_stat_row(card: Control, r: Dictionary, pos: Vector2, sz: Vector2):
	var row = Panel.new()
	row.position = pos
	row.size = sz
	row.add_theme_stylebox_override("panel", _flat(r["bg"], _fs(18), r["line"], 2))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)

	var icon_sz = sz.y * 0.68
	var icon = _tex_rect(IMG_USERS + str(r["icon"]))
	icon.position = Vector2(_s(12), (sz.y - icon_sz) / 2.0)
	icon.size = Vector2(icon_sz, icon_sz)
	row.add_child(icon)

	var pill_w = _s(96)
	var pill_h = _s(38)
	var text_x = _s(12) + icon_sz + _s(10)
	var text_w = maxf(0.0, sz.x - text_x - pill_w - _s(24))

	var title = _make_label(str(r["title"]), _fs(19), r["text"], Vector2(text_x, sz.y / 2.0 - _s(26)), Vector2(text_w, _s(26)))
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	var sub = _make_label(str(r["sub"]), _fs(12), r["text"], Vector2(text_x, sz.y / 2.0 + _s(1)), Vector2(text_w, _s(20)))
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(sub)

	var pill = Panel.new()
	pill.position = Vector2(sz.x - pill_w - _s(12), (sz.y - pill_h) / 2.0)
	pill.size = Vector2(pill_w, pill_h)
	pill.add_theme_stylebox_override("panel", _flat(r["pill"], int(pill_h / 2.0)))
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pill)

	var val = Label.new()
	val.text = "-"
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val.clip_text = true
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val.add_theme_font_size_override("font_size", _fs(21))
	val.add_theme_color_override("font_color", COL_TEXT_DARK)
	pill.add_child(val)
	val.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stat_value_labels[str(r["key"])] = val


# ---------------------------------------------------------------
# AWARDS tab
# ---------------------------------------------------------------
# 12 month cards for the selected year. A month is "unlocked" (full
# colour trophy) only when every daily challenge of that month was done;
# otherwise the trophy is blurred / greyed / faded.
const MONTH_NAMES := ["January", "February", "March", "April", "May", "June",
	"July", "August", "September", "October", "November", "December"]


func _stepper_area() -> float:
	return _s(44) + _s(16)


func _build_awards_tab():
	var plate_w = cw - side * 2.0

	# Year stepper (inside the white plate)
	var arrow = _s(44)
	var stepper_top = _s(2)
	var prev_btn = _make_icon_button(IMG_AWARD + "prev.png", "<", Vector2(cw / 2.0 - _s(64) - arrow / 2.0, stepper_top), arrow)
	prev_btn.pressed.connect(func(): _shift_awards_year(-1))
	content_holder.add_child(prev_btn)

	var next_btn = _make_icon_button(IMG_AWARD + "next.png", ">", Vector2(cw / 2.0 + _s(64) - arrow / 2.0, stepper_top), arrow)
	next_btn.pressed.connect(func(): _shift_awards_year(1))
	content_holder.add_child(next_btn)

	awards_year_label = Label.new()
	awards_year_label.text = str(awards_year)
	awards_year_label.position = Vector2(0, stepper_top)
	awards_year_label.size = Vector2(cw, arrow)
	awards_year_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	awards_year_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	awards_year_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	awards_year_label.add_theme_font_size_override("font_size", _fs(26))
	awards_year_label.add_theme_color_override("font_color", Color(1, 1, 1))
	awards_year_label.add_theme_color_override("font_outline_color", Color(0, 0.15, 0.4, 0.55))
	awards_year_label.add_theme_constant_override("outline_size", _fs(5))
	content_holder.add_child(awards_year_label)

	var grid_top = _stepper_area() + _s(12)
	# Which months are complete comes from the locally saved daily dates.
	GameData.refresh_awards_local(awards_year)

	var scroll = UiKit.make_centered_scroll(Vector2(0, grid_top), Vector2(cw, maxf(0.0, content_holder.size.y - grid_top - _s(18))))
	content_holder.add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)

	var gap = _s(10)
	var inner_w = plate_w - _s(28)
	var cell_w = (inner_w - gap * 2.0) / 3.0

	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", int(gap))
	grid.add_theme_constant_override("v_separation", int(_s(12)))
	grid.custom_minimum_size = Vector2(inner_w, 0)
	center.add_child(grid)

	for m in range(1, 13):
		grid.add_child(_make_award_cell(m, cell_w))


func _shift_awards_year(delta: int):
	awards_year += delta
	Analytics.track("profile_awards_year", {"year": awards_year})
	_switch_tab("awards")

func _make_award_cell(month: int, cell_w: float) -> Control:
	var unlocked = GameData.is_month_award_unlocked(awards_year, month)
	var cell_h = cell_w * 1.2

	var cell = Control.new()
	cell.custom_minimum_size = Vector2(cell_w, cell_h)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# card background (month{n}.png) - faded when locked
	var bg_path = IMG_AWARD + "month%d.png" % month
	if ResourceLoader.exists(bg_path):
		var bg = _tex_rect(bg_path, false)
		bg.position = Vector2.ZERO
		bg.size = Vector2(cell_w, cell_h)
		bg.modulate = Color(1, 1, 1, 1) if unlocked else Color(1, 1, 1, 0.42)
		cell.add_child(bg)
	else:
		var bgp = Panel.new()
		bgp.size = Vector2(cell_w, cell_h)
		bgp.add_theme_stylebox_override("panel", _flat(Color(0.93, 0.9, 0.97, 1.0 if unlocked else 0.42), _fs(20)))
		bgp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(bgp)

	# trophy - blurred/greyed/faded when the month isn't fully completed
	var trophy = _tex_rect(IMG_AWARD + "award%d.png" % month)
	trophy.position = Vector2(cell_w * 0.12, cell_h * 0.06)
	trophy.size = Vector2(cell_w * 0.76, cell_h * 0.58)
	if not unlocked:
		trophy.material = _get_locked_material()
	cell.add_child(trophy)

	# month-name pill (monthbg.png)
	var pill_w = cell_w * 0.84
	var pill_h = maxf(_s(22), pill_w * (512.0 / 1844.0) * 1.15)
	var pill_pos = Vector2((cell_w - pill_w) / 2.0, cell_h - pill_h - cell_h * 0.08)
	var pill_path = IMG_AWARD + "monthbg.png"
	if ResourceLoader.exists(pill_path):
		var pill = _tex_rect(pill_path, false)
		pill.position = pill_pos
		pill.size = Vector2(pill_w, pill_h)
		pill.modulate = Color(1, 1, 1, 1) if unlocked else Color(1, 1, 1, 0.5)
		cell.add_child(pill)
	else:
		var pp = Panel.new()
		pp.position = pill_pos
		pp.size = Vector2(pill_w, pill_h)
		pp.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.9 if unlocked else 0.55), int(pill_h / 2.0)))
		pp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(pp)

	var lbl = Label.new()
	lbl.text = MONTH_NAMES[month - 1]
	lbl.position = pill_pos
	lbl.size = Vector2(pill_w, pill_h)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", clampi(int(cell_w * 0.115), 10, 24))
	lbl.add_theme_color_override("font_color", Color(0.45, 0.3, 0.18) if unlocked else Color(0.62, 0.45, 0.3, 0.45))
	cell.add_child(lbl)

	return cell


# ---------------------------------------------------------------
# COLLECTION tab (crowns)
# ---------------------------------------------------------------
func _build_collection_tab():
	var plate_w = cw - side * 2.0
	var grid_top = _s(14)
	var scroll = UiKit.make_centered_scroll(Vector2(0, grid_top), Vector2(cw, maxf(0.0, content_holder.size.y - grid_top - _s(18))))
	content_holder.add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)

	var gap = _s(10)
	var inner_w = plate_w - _s(28)
	var cell_w = (inner_w - gap * 2.0) / 3.0

	# Rows of 3; every row is centered, so a short last row (2 crowns)
	# sits in the middle like the design.
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation", int(_s(14)))
	col.custom_minimum_size = Vector2(inner_w, 0)
	center.add_child(col)

	var done = GameData.get_levels_completed()
	var total = GameData.CROWNS.size()
	var i = 0
	while i < total:
		var row = HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", int(gap))
		col.add_child(row)
		for j in range(3):
			if i >= total:
				break
			row.add_child(_make_crown_cell(GameData.CROWNS[i], i + 1, done, cell_w))
			i += 1


# One crown card: crown/frem.png frame + crown art + name + rank/needed.
# Locked crowns are simply faded (frame, crown and text together).
func _make_crown_cell(crown: Dictionary, rank: int, levels_done: int, cell_w: float) -> Control:
	var need = int(crown["level"])
	var unlocked = levels_done >= need
	var cell_h = cell_w * (512.0 / 387.0)   # frem.png aspect

	var cell = Control.new()
	cell.custom_minimum_size = Vector2(cell_w, cell_h)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.modulate = Color(1, 1, 1, 1) if unlocked else Color(1, 1, 1, 0.45)

	# frame
	var frame_path = "res://images/crown/frem.png"
	if ResourceLoader.exists(frame_path):
		var fr = _tex_rect(frame_path, false)
		fr.position = Vector2.ZERO
		fr.size = Vector2(cell_w, cell_h)
		cell.add_child(fr)
	else:
		var fp = Panel.new()
		fp.size = Vector2(cell_w, cell_h)
		fp.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.9), _fs(14), Color(0.85, 0.65, 0.2), 3))
		fp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(fp)

	# crown art, upper part of the frame
	var icon = _tex_rect(GameData.crown_image_path(str(crown["id"])))
	icon.position = Vector2(cell_w * 0.14, cell_h * 0.15)
	icon.size = Vector2(cell_w * 0.72, cell_h * 0.40)
	cell.add_child(icon)

	var txt_col = Color(0.1, 0.06, 0.03)
	var name_h = cell_h * 0.10
	var name_lbl = _make_label("\"%s\" season" % str(crown["name"]), clampi(int(cell_w * 0.088), 9, 22), txt_col, Vector2(cell_w * 0.08, cell_h * 0.62), Vector2(cell_w * 0.84, name_h))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(name_lbl)

	var sub_text = "Crown rank %d" % rank if unlocked else "Clear %d levels" % need
	var sub_lbl = _make_label(sub_text, clampi(int(cell_w * 0.075), 8, 18), txt_col, Vector2(cell_w * 0.08, cell_h * 0.72), Vector2(cell_w * 0.84, name_h))
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(sub_lbl)

	return cell


# Builds a round.png-framed circle sized to `sz`.
func _make_round_frame(pos: Vector2, sz: float) -> Control:
	var holder = Control.new()
	holder.position = pos
	holder.size = Vector2(sz, sz)
	var path = "res://images/tiles/profile/round.png"
	if ResourceLoader.exists(path):
		var tex = TextureRect.new()
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.texture = load(path)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(tex)
	else:
		var p = Panel.new()
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.add_theme_stylebox_override("panel", _flat(Color(0.3, 0.55, 0.9), int(sz / 2), Color(1, 0.85, 0.4, 0.95), 3))
		holder.add_child(p)
	return holder


func _display_stats():
	nickname_label.text = GameData.nickname if GameData.nickname != "" else "Guest"

	var flag = _flag_emoji(GameData.country_code)
	var country_txt = GameData.country_name if GameData.country_name != "" else "Unknown"
	country_label.text = (flag + " " if flag != "" else "") + country_txt

	status_label.text = "Online" if GameData.is_online else "Offline"
	var dsb: StyleBoxFlat = status_dot.get_theme_stylebox("panel")
	dsb.bg_color = Color(0.3, 0.85, 0.4) if GameData.is_online else Color(0.6, 0.6, 0.65)

	var wisdom_val = GameData.get_display_wisdom()
	var levels_val = GameData.get_levels_completed()
	var games_val = GameData.games_played
	var daily_val = GameData.get_daily_challenges_completed()

	# Only the STATS tab has these rows on screen.
	if stat_value_labels.has("wisdom"):
		stat_value_labels["wisdom"].text = str(wisdom_val)
		stat_value_labels["levels_completed"].text = str(levels_val)
		stat_value_labels["games_played"].text = str(games_val)
		stat_value_labels["playing_since"].text = "%d days" % GameData.get_playing_since_days()
		stat_value_labels["daily_challenges"].text = str(daily_val)

	_update_avatar()

	# ---------- Edit button: backgrounds/level.png + "Edit" ----------
	if not has_node("EditBtn"):
		var edit_btn = Button.new()
		edit_btn.name = "EditBtn"
		edit_btn.text = "Edit"
		edit_btn.focus_mode = Control.FOCUS_NONE
		var lvl_path = IMG_BG + "level.png"
		var esb: StyleBox
		if ResourceLoader.exists(lvl_path):
			var st = StyleBoxTexture.new()
			st.texture = load(lvl_path)
			esb = st
		else:
			esb = _flat(Color(0.55, 0.78, 0.2), _fs(30), Color(0.25, 0.4, 0.15), 4)
		for state in ["normal", "hover", "pressed", "focus"]:
			edit_btn.add_theme_stylebox_override(state, esb)
		edit_btn.add_theme_font_size_override("font_size", _fs(30))
		for cname in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			edit_btn.add_theme_color_override(cname, Color(1, 1, 1))
		edit_btn.add_theme_color_override("font_outline_color", Color(0.2, 0.32, 0.1))
		edit_btn.add_theme_constant_override("outline_size", _fs(7))
		edit_btn.pressed.connect(_open_edit_popup)
		add_child(edit_btn)
		_place_edit_button()

	if toast_label == null:
		toast_label = Label.new()
		toast_label.position = Vector2(0, size.y - _s(170))
		toast_label.size = Vector2(size.x, _s(40))
		toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast_label.add_theme_font_size_override("font_size", _fs(18))
		toast_label.add_theme_color_override("font_color", Color(1, 1, 1))
		toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		toast_label.add_theme_constant_override("outline_size", _fs(5))
		toast_label.modulate.a = 0.0
		add_child(toast_label)

func _place_edit_button():
	if not has_node("EditBtn"):
		return
	var btn: Control = get_node("EditBtn")
	var btn_w = minf(_s(230), cw * 0.6)
	var btn_h = btn_w * (512.0 / 1792.0)
	btn.size = Vector2(btn_w, btn_h)
	var y_under_card = content_y + stats_card_bottom + _s(14)
	var y_bottom = size.y - btn_h - _s(24) - ad_reserve
	btn.position = Vector2((size.x - btn_w) / 2.0, minf(y_under_card, y_bottom))

func _make_image_button(node_name: String, image_path: String, fallback_text: String, fallback_icon_path: String = "") -> BaseButton:
	if ResourceLoader.exists(image_path):
		var btn = TextureButton.new()
		btn.name = node_name
		btn.texture_normal = load(image_path)
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.focus_mode = Control.FOCUS_NONE
		return btn

	var btn = Button.new()
	btn.name = node_name
	btn.text = fallback_text
	btn.focus_mode = Control.FOCUS_NONE
	var esb_fallback = _flat(UiKit.THEME_PANEL, 38, Color(1, 0.85, 0.4, 0.9), 2)
	for state in ["normal", "hover", "pressed", "focus"]:
		btn.add_theme_stylebox_override(state, esb_fallback)
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	if fallback_icon_path != "" and ResourceLoader.exists(fallback_icon_path):
		btn.icon = load(fallback_icon_path)
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 22)
	return btn

func _update_avatar():
	var pid = _effective_portrait()
	if pid != "":
		avatar_icon.texture = load(GameData.get_portrait_image_path(pid))
		avatar_icon.visible = true
		avatar_fallback_label.visible = false
		return

	var fallback_letter = GameData.nickname.substr(0, 1).to_upper() if GameData.nickname != "" else "?"
	avatar_icon.visible = false
	avatar_fallback_label.visible = true
	avatar_fallback_label.text = fallback_letter

func _effective_portrait() -> String:
	var pid = str(GameData.portrait)
	if GameData.is_portrait_ready(pid) and ResourceLoader.exists(GameData.get_portrait_image_path(pid)):
		return pid
	for p in GameData.PORTRAITS:
		if GameData.is_portrait_ready(p) and ResourceLoader.exists(GameData.get_portrait_image_path(p)):
			return str(p)
	return ""

func _flag_emoji(country_code: String) -> String:
	if country_code.length() != 2:
		return ""
	var cc = country_code.to_upper()
	var base = 0x1F1E6  # regional indicator symbol letter A
	var s = ""
	for ch in cc:
		s += char(base + (ch.unicode_at(0) - 65))
	return s


func _show_toast(msg: String):
	if toast_label == null:
		return
	toast_label.text = msg
	toast_label.modulate.a = 0.0
	var t = create_tween()
	t.tween_property(toast_label, "modulate:a", 1.0, 0.15)
	t.tween_interval(1.2)
	t.tween_property(toast_label, "modulate:a", 0.0, 0.3)


# ---------------------------------------------------------------
# Edit Profile popup
# ---------------------------------------------------------------

# "—• Enter a nickname •—" style heading (left.png + text + right.png)
func _make_divider(parent: Control, text: String, y: float, panel_w: float, h: float) -> void:
	# Layout: [line ---o]  Text  [o--- line]  - dots text ke bilkul paas, lines bahar ki taraf fade.
	# left.png = (line fade -> dot) LEFT side pe, right.png = (dot -> line fade) RIGHT side pe.
	var fsz = _fs(17)
	var dot_h = _s(13)                      # image height = dot diameter
	var line_w = dot_h * (2996.0 / 512.0)   # left.png / right.png aspect
	var gap = _s(6)                         # dot aur text ke beech ka gap (kam = aur paas)

	var font: Font = theme.default_font if (theme != null and theme.default_font != null) else ThemeDB.fallback_font
	var tw = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	var cx = panel_w / 2.0
	var dy = y + (h - dot_h) / 2.0

	var left = _tex_rect(IMG_USERS + "left.png", false)
	left.position = Vector2(cx - tw / 2.0 - gap - line_w, dy)
	left.size = Vector2(line_w, dot_h)
	parent.add_child(left)

	var right = _tex_rect(IMG_USERS + "right.png", false)
	right.position = Vector2(cx + tw / 2.0 + gap, dy)
	right.size = Vector2(line_w, dot_h)
	parent.add_child(right)

	var lbl = _make_label(text, fsz, Color(0.45, 0.3, 0.18), Vector2(cx - tw / 2.0 - _s(2), y - fsz * 0.14), Vector2(tw + _s(4), h))   # text thoda upar (dots ke center me)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = false
	parent.add_child(lbl)



func _open_edit_popup():
	if edit_overlay != null:
		return

	var vw = size.x
	var vh = size.y

	edit_overlay = Control.new()
	edit_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	edit_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(edit_overlay)

	# Piche ka background blur + halka dark (BLUR_SHADER_CODE).
	var dim = ColorRect.new()
	dim.color = Color(1, 1, 1, 1)
	dim.material = _get_blur_material()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	edit_overlay.add_child(dim)

	# ---------- sizes (sab `u` se scale hote hain) ----------
	var panel_w = minf(_s(400), vw * 0.86)

	var header_path = "res://images/tiles/profile/editheader.png"
	var has_header = ResourceLoader.exists(header_path)
	var hdr_w = panel_w * 0.98                                   # header badi karni ho to ye 0.98 badhao
	var hdr_h = hdr_w * (512.0 / 1531.0) if has_header else _s(56)
	var hdr_up = hdr_h * 0.68                                    # header ka kitna hissa popup ke UPAR rahe (zyada = aur upar)

	var label_h = _s(22)
	var inp_w = panel_w * 0.84
	var inp_h = inp_w * (512.0 / 3179.0)                         # inputbg.png aspect

	var cols = 3
	var cell = panel_w * 0.2
	var gap_x = panel_w * 0.09
	var gap_y = _s(16)
	var count = GameData.PORTRAITS.size()
	var rows = ceili(count / float(cols))
	var grid_w = cols * cell + (cols - 1) * gap_x
	var grid_h = rows * cell + (rows - 1) * gap_y

	var confirm_w = panel_w * 0.56
	var confirm_h = confirm_w * (512.0 / 1792.0)                 # conform.png aspect

	# ---------- vertical layout ----------
	var y_nick_lbl = (hdr_h - hdr_up) + _s(20)
	var y_input = y_nick_lbl + label_h + _s(10)
	var y_av_lbl = y_input + inp_h + _s(20)
	var y_grid = y_av_lbl + label_h + _s(14)
	var y_confirm = y_grid + grid_h + _s(22)
	var panel_h = y_confirm + confirm_h + _s(26)
	var panel_y = maxf((vh - panel_h) / 2.0, hdr_up + _s(10))

	var panel = Control.new()
	panel.position = Vector2((vw - panel_w) / 2.0, panel_y)
	panel.size = Vector2(panel_w, panel_h)
	edit_overlay.add_child(panel)

	# ---------- popup background ----------
	var psb_fallback = _flat(Color(0.99, 0.91, 0.8), 32, Color(0.8, 0.6, 0.35), 3)
	var bg_panel = Panel.new()
	bg_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_panel.add_theme_stylebox_override("panel", UiKit.make_bg_stylebox("res://images/tiles/profile/editbg.png", 120, psb_fallback))
	panel.add_child(bg_panel)

	# ---------- header (EDIT PROFILE) : bada + upar ----------
	if has_header:
		var header = TextureRect.new()
		header.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		header.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.texture = load(header_path)
		header.size = Vector2(hdr_w, hdr_h)
		header.position = Vector2((panel_w - hdr_w) / 2.0, -hdr_up)
		panel.add_child(header)
	else:
		var banner = Panel.new()
		banner.position = Vector2(panel_w * 0.1, -hdr_up)
		banner.size = Vector2(panel_w * 0.8, hdr_h)
		banner.add_theme_stylebox_override("panel", _flat(Color(0.12, 0.35, 0.68), 28, Color(1, 0.85, 0.4, 0.9), 3))
		panel.add_child(banner)
		banner.add_child(_make_label("EDIT PROFILE", _fs(24), Color(1, 1, 1), Vector2.ZERO, banner.size))

	# ---------- close (backgrounds/close.png) ----------
	var close_sz = _s(42)
	var close_btn = _make_icon_button(IMG_BG + "close.png", "X", Vector2(panel_w - close_sz * 0.72, -close_sz * 0.32), close_sz)
	close_btn.pressed.connect(_close_edit_popup)
	panel.add_child(close_btn)

	# ---------- nickname ----------
	_make_divider(panel, "Enter a nickname", y_nick_lbl, panel_w, label_h)

	var inp_x = (panel_w - inp_w) / 2.0
	var inp_path = IMG_USERS + "inputbg.png"
	if ResourceLoader.exists(inp_path):
		var inp_bg = _tex_rect(inp_path, false)
		inp_bg.position = Vector2(inp_x, y_input)
		inp_bg.size = Vector2(inp_w, inp_h)
		panel.add_child(inp_bg)
	else:
		var inp_fb = Panel.new()
		inp_fb.position = Vector2(inp_x, y_input)
		inp_fb.size = Vector2(inp_w, inp_h)
		inp_fb.add_theme_stylebox_override("panel", _flat(Color(0.97, 0.9, 0.8), int(inp_h / 2.0), Color(0.8, 0.6, 0.35), 2))
		inp_fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(inp_fb)

	var txt_col = Color(0.38, 0.24, 0.12)
	var nick_field = LineEdit.new()
	nick_field.name = "NickField"
	nick_field.position = Vector2(inp_x, y_input)
	nick_field.size = Vector2(inp_w, inp_h)
	nick_field.text = GameData.nickname
	nick_field.placeholder_text = "Nickname"
	nick_field.max_length = 20
	nick_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	nick_field.add_theme_font_size_override("font_size", _fs(20))
	# Koi blue/default box nahi - sirf inputbg.png dikhe
	var empty_sb = StyleBoxEmpty.new()
	empty_sb.content_margin_left = inp_h * 0.95    # right side pe pencil ke liye jagah (symmetric = text center)
	empty_sb.content_margin_right = inp_h * 0.95
	for st in ["normal", "focus", "read_only"]:
		nick_field.add_theme_stylebox_override(st, empty_sb)
	nick_field.add_theme_color_override("font_color", txt_col)
	nick_field.add_theme_color_override("font_placeholder_color", Color(txt_col.r, txt_col.g, txt_col.b, 0.5))
	nick_field.add_theme_color_override("caret_color", txt_col)
	panel.add_child(nick_field)

	# pencil (users/edit.png) - tap karne pe field focus ho jaye
	var pen_sz = inp_h * 0.46
	var pen_btn = _make_icon_button(IMG_USERS + "edit.png", "e",
		Vector2(inp_x + inp_w - pen_sz - inp_h * 0.5, y_input + (inp_h - pen_sz) / 2.0), pen_sz)
	pen_btn.pressed.connect(func():
		nick_field.grab_focus()
		nick_field.caret_column = nick_field.text.length()
	)
	panel.add_child(pen_btn)

	# ---------- avatars ----------
	_make_divider(panel, "Choose Avatar", y_av_lbl, panel_w, label_h)

	# Dictionary reference se capture hoti hai -> sab lambdas ko live selection dikhta hai
	var selected_ref := {"id": _effective_portrait()}
	var badges := {}

	var select_fn: Callable = func(id: String):
		selected_ref.id = id
		for k in badges.keys():
			badges[k].visible = (k == id)

	var col = VBoxContainer.new()
	col.position = Vector2((panel_w - grid_w) / 2.0, y_grid)
	col.custom_minimum_size = Vector2(grid_w, 0)
	col.add_theme_constant_override("separation", int(gap_y))
	panel.add_child(col)

	var i = 0
	while i < count:
		var row = HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER           # adhuri last row bhi center me
		row.add_theme_constant_override("separation", int(gap_x))
		col.add_child(row)
		for j in range(cols):
			if i >= count:
				break
			var pid = GameData.PORTRAITS[i]
			i += 1

			var holder = Control.new()
			holder.custom_minimum_size = Vector2(cell, cell)
			row.add_child(holder)

			# NO round.png / blue circle - portrait image apni ring ke saath seedha
			var art_path = GameData.get_portrait_image_path(pid)
			var btn: BaseButton
			if GameData.is_portrait_ready(pid) and ResourceLoader.exists(art_path):
				var tb = TextureButton.new()
				tb.ignore_texture_size = true      # texture se pehle set karo
				tb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
				tb.texture_normal = load(art_path)
				btn = tb
			else:
				var fb = Button.new()
				fb.text = str(pid).trim_prefix("icon")
				var fsb = _flat(Color(0.25, 0.55, 0.85), int(cell / 2.0), Color(1, 1, 1, 0.35), 2)
				for state in ["normal", "hover", "pressed", "focus"]:
					fb.add_theme_stylebox_override(state, fsb)
				fb.add_theme_font_size_override("font_size", _fs(22))
				btn = fb
			btn.focus_mode = Control.FOCUS_NONE
			holder.add_child(btn)
			btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

			# green tick (backgrounds/right.png) - sirf selected pe
			var bs = cell * 0.4
			var badge = _tex_rect(IMG_BG + "right.png")
			badge.size = Vector2(bs, bs)
			badge.position = Vector2(cell - bs * 0.9, cell - bs * 0.9)
			holder.add_child(badge)

			btn.pressed.connect(select_fn.bind(pid))
			badges[pid] = badge

	select_fn.call(selected_ref.id)

	# ---------- confirm ----------
	var confirm_btn = _make_image_button("ConfirmBtn", "res://images/tiles/profile/conform.png", "  CONFIRM", "res://images/tiles/profile/check.png")
	confirm_btn.position = Vector2((panel_w - confirm_w) / 2.0, y_confirm)
	confirm_btn.size = Vector2(confirm_w, confirm_h)
	confirm_btn.pressed.connect(func():
		_confirm_edit(nick_field.text.strip_edges(), selected_ref.id)
	)
	panel.add_child(confirm_btn)

func _confirm_edit(new_nickname: String, new_portrait: String):
	if new_nickname == "":
		Analytics.track("profile_edit_error", {"reason": "empty_nickname"})
		_show_toast("Nickname can't be empty")
		return

	Analytics.track("profile_edit_confirm", {
		"nickname_changed": new_nickname != GameData.nickname,
		"avatar_changed": GameData.normalize_portrait(new_portrait) != str(GameData.portrait),
		"avatar": new_portrait,
	})
	# Saved on the device. (Uploaded to the DB later, with Google login.)
	GameData.nickname = new_nickname
	GameData.portrait = GameData.normalize_portrait(new_portrait)
	GameData.save_game()
	_close_edit_popup()
	_display_stats()
	_show_toast("Profile updated")

func _close_edit_popup():
	if edit_overlay != null:
		edit_overlay.queue_free()
		edit_overlay = null
