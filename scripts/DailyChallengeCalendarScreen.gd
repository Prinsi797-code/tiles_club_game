extends Control

var viewed_year: int
var viewed_month: int   # 1-12
var completed_dates: Array = []   # ["YYYY-MM-DD", ...] for the viewed month
var today_str: String = ""
var selected_date: String = ""

var title_label: Label
var grid: GridContainer
var play_btn: Button
var trophy_rect: TextureRect
var day_buttons: Dictionary = {}   # "YYYY-MM-DD" -> Button
var u: float = 1.0                 # 1 design unit in pixels
var _celebrating := false          # award popup abhi khula hai ya nahi

const MONTH_NAMES := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-ExtraBold.ttf"
const SPLASH_PATH := "res://images/backgrounds/splash.png"
const BUBBLE_PATH := "res://images/challenge/bg.png"
const COMPLETE_PATH := "res://images/challenge/complete.png"
const PLAY_BG_PATH := "res://images/backgrounds/level.png"
const AWARD_BG_SHEET := "res://images/lotties/starburst_sheet.png"
const AWARD_BG_FRAMES := 100
const AWARD_BG_COLUMNS := 10
const AWARD_BG_FRAME_PX := 320
const AWARD_BG_SECONDS := 12.0    # pehle 5.07 tha. Bada number = slow (15.0 = aur slow)
const AWARD_BG_SCALE := 0.7       # pehle 0.88 tha. Chhota number = chhoti effect
const AWARD_BG_MASK_R := 0.46
const LOCKED_WHITE_AMOUNT := 0.65   # 0 = no layer, 1 = pure white silhouette
const BACK_PATH := "res://images/backgrounds/backbutton.png"
const PREV_PATH := "res://images/challenge/prev.png"
const NEXT_PATH := "res://images/challenge/next.png"

# ---- Award celebration popup (month complete hone par) ----
# Success lottie ki sprite sheet yaha rakho. Frames/columns/px apni sheet ke hisaab se badlo.
const SUCCESS_SHEET := "res://images/backgrounds/success_sheet.png"
const SUCCESS_FRAMES := 43
const SUCCESS_COLUMNS := 8
const SUCCESS_FRAME_SIZE := Vector2(500, 340)   # sheet ka ek frame (width x height)
const SUCCESS_SECONDS := 1.42                    # ek loop ka time (original 85 frames @ 60fps)
const BLUR_LOD := 3.0               # bada number = zyada blur
const DIM_ALPHA := 0.45             # blur ke upar kitna andhera

const BROWN := Color("#743D1B")
const NUM_OUTLINE := Color("#7A4A1E")
const SELECTED_RING := Color(1, 1, 1, 1.0)               # white

func _ready():
	var now = Time.get_date_dict_from_system()
	viewed_year = now["year"]
	viewed_month = now["month"]
	today_str = "%04d-%02d-%02d" % [now["year"], now["month"], now["day"]]

	# GameScreen ne bola ho ki is month ka award dikhana hai -> wahi month kholo
	var force_celebrate := false
	if GameData.has_meta("celebrate_month"):
		var cm: Vector2i = GameData.get_meta("celebrate_month")
		viewed_year = cm.x
		viewed_month = cm.y
		GameData.remove_meta("celebrate_month")
		force_celebrate = true

	_build_ui()
	_fade_in()

	if force_celebrate:
		# award flag pehle se set ho ya na ho, popup har haal me dikhao
		_load_month(false)
		GameData.set_month_award(viewed_year, viewed_month, true)
		_set_trophy_locked_look(false)
		_celebrate_later()
	else:
		_load_month(true)
	Analytics.screen("daily_challenge")
	
func _fade_in():
	modulate.a = 0.0
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.25)

func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var vw = size.x
	var vh = size.y
	u = vw / 301.0

	var bg = TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SPLASH_PATH):
		bg.texture = load(SPLASH_PATH)
	else:
		var fallback = ColorRect.new()
		fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
		fallback.color = Color(0.25, 0.45, 0.85)
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(fallback)
	add_child(bg)

	# ---- Back button (unchanged) ----
	var back_btn = _make_nav_button(BACK_PATH, "<", Vector2(20, UiKit.HEADER_TOP), UiKit.HEADER_BTN_SZ)
	back_btn.pressed.connect(func():
		Analytics.track("daily_back")
		GameData.goto_scene("res://scenes/MainMenu.tscn"))
	add_child(back_btn)

	# ---- Trophy inside a glass bubble ----
	var bubble_sz = 125.0 * u
	var trophy_cy = 132.0 * u
	var trophy_bubble = TextureRect.new()
	trophy_bubble.position = Vector2((vw - bubble_sz) / 2.0, trophy_cy - bubble_sz / 2.0)
	trophy_bubble.size = Vector2(bubble_sz, bubble_sz)
	trophy_bubble.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy_bubble.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BUBBLE_PATH):
		trophy_bubble.texture = load(BUBBLE_PATH)
	add_child(trophy_bubble)

	_add_award_lottie(Vector2(vw / 2.0, trophy_cy), bubble_sz)

	var trophy_sz = 78.0 * u
	trophy_rect = TextureRect.new()
	trophy_rect.position = Vector2((vw - trophy_sz) / 2.0, trophy_cy - trophy_sz / 2.0)
	trophy_rect.size = Vector2(trophy_sz, trophy_sz)
	trophy_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(trophy_rect)

	var row_cy = 203.0 * u
	var nav_sz = 36.0 * u
	var nav_y = row_cy - nav_sz / 2.0

	title_label = Label.new()
	title_label.position = Vector2(0, row_cy - 20.0 * u)
	title_label.size = Vector2(vw, 40.0 * u)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.add_theme_font_override("font", load(FONT_PATH))
	title_label.add_theme_font_size_override("font_size", int(15.0 * u))
	title_label.add_theme_color_override("font_color", BROWN)
	title_label.add_theme_color_override("font_outline_color", Color(1, 1, 1))
	title_label.add_theme_constant_override("outline_size", int(max(4.0, 4.0 * u)))
	add_child(title_label)

	var prev_btn = _make_nav_button(PREV_PATH, "<", Vector2(57.0 * u, nav_y), nav_sz)
	prev_btn.pressed.connect(func(): _shift_month(-1))
	add_child(prev_btn)

	var next_btn = _make_nav_button(NEXT_PATH, ">", Vector2(vw - 57.0 * u - nav_sz, nav_y), nav_sz)
	next_btn.pressed.connect(func(): _shift_month(1))
	add_child(next_btn)

	# ---- Play button ----
	var play_w = 183.0 * u
	var play_h = play_w / 3.5   # level.png is 1792x512 (3.5:1)
	var play_top = vh - 96.0 * u

	# ---- Date grid ----
	var grid_top = 240.0 * u
	var scroll = UiKit.make_centered_scroll(Vector2(0, grid_top), Vector2(vw, max(play_top - grid_top - 6.0 * u, 100.0)))
	add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)

	grid = GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", int(6.5 * u))
	grid.add_theme_constant_override("v_separation", int(9.0 * u))
	center.add_child(grid)

	play_btn = Button.new()
	play_btn.text = "Play"
	play_btn.position = Vector2((vw - play_w) / 2.0, play_top)
	play_btn.size = Vector2(play_w, play_h)
	play_btn.focus_mode = Control.FOCUS_NONE
	var psb: StyleBox
	if ResourceLoader.exists(PLAY_BG_PATH):
		var tsb = StyleBoxTexture.new()
		tsb.texture = load(PLAY_BG_PATH)
		psb = tsb
	else:
		psb = UiKit.make_main_button_stylebox(UiKit.THEME_ACCENT)   # fallback
	for state in ["normal", "hover", "pressed", "focus"]:
		play_btn.add_theme_stylebox_override(state, psb)
	play_btn.add_theme_font_size_override("font_size", int(21.0 * u))
	play_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	play_btn.add_theme_color_override("font_outline_color", Color("#3F5E2C"))
	play_btn.add_theme_constant_override("outline_size", int(6.0 * u))
	play_btn.add_theme_font_override("font", load(FONT_PATH))
	play_btn.pressed.connect(_on_play_pressed)
	add_child(play_btn)
	
func _make_nav_button(tex_path: String, fallback_text: String, pos: Vector2, sz: float) -> BaseButton:
	if ResourceLoader.exists(tex_path):
		var tb = TextureButton.new()
		tb.texture_normal = load(tex_path)
		tb.ignore_texture_size = true
		tb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		tb.position = pos
		tb.size = Vector2(sz, sz)
		tb.focus_mode = Control.FOCUS_NONE
		return tb
	var b = Button.new()
	b.text = fallback_text
	b.position = pos
	b.size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _shift_month(delta: int):
	viewed_month += delta
	if viewed_month > 12:
		viewed_month = 1
		viewed_year += 1
	elif viewed_month < 1:
		viewed_month = 12
		viewed_year -= 1
	Analytics.track("daily_month_change", {
		"direction": "next" if delta > 0 else "prev",
		"month": viewed_month,
		"year": viewed_year,
	})
	_load_month()


func _load_month(celebrate: bool = false):
	title_label.text = "%s %d" % [MONTH_NAMES[viewed_month - 1], viewed_year]
	selected_date = ""
	completed_dates = GameData.get_completed_dates_for_month(viewed_year, viewed_month)
	
	_update_trophy(GameData.is_month_award_unlocked(viewed_year, viewed_month) or _is_month_fully_complete(), celebrate)
	_rebuild_grid()

func _update_trophy(unlocked: bool, celebrate: bool = false):
	# set_month_award se PEHLE check karo ki award pehle se unlocked tha ya nahi
	var was_unlocked = GameData.is_month_award_unlocked(viewed_year, viewed_month)

	var path = "res://images/award/award%d.png" % viewed_month
	trophy_rect.texture = load(path) if ResourceLoader.exists(path) else null
	_set_trophy_locked_look(not unlocked)
	GameData.set_month_award(viewed_year, viewed_month, unlocked)

	# Pehli baar unlock hua hai -> blur + award + success animation
	if celebrate and unlocked and not was_unlocked:
		_celebrate_later()

func _set_trophy_locked_look(locked: bool):
	if trophy_rect.material == null:
		var sh = Shader.new()
		sh.code = """
shader_type canvas_item;
uniform float whiten : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(mix(c.rgb, vec3(1.0), whiten), c.a);
}
"""
		var mat = ShaderMaterial.new()
		mat.shader = sh
		trophy_rect.material = mat
	(trophy_rect.material as ShaderMaterial).set_shader_parameter("whiten", LOCKED_WHITE_AMOUNT if locked else 0.0)

const AWARD_BG_MASK_SOFT := 0.05  # circle ke kinare ka halka fade

func _add_award_lottie(center: Vector2, sz: float):
	if not ResourceLoader.exists(AWARD_BG_SHEET):
		push_warning("DailyChallenge: %s missing - award background animation skipped" % AWARD_BG_SHEET)
		return
	var atlas = AtlasTexture.new()
	atlas.atlas = load(AWARD_BG_SHEET)
	var px = float(AWARD_BG_FRAME_PX)
	atlas.region = Rect2(0, 0, px, px)

	var s = sz * AWARD_BG_SCALE
	var anim = TextureRect.new()
	anim.texture = atlas
	anim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	anim.stretch_mode = TextureRect.STRETCH_SCALE
	anim.size = Vector2(s, s)
	anim.position = center - anim.size / 2.0
	anim.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Circle mask: bubble ke bahar ka hissa (aur sheet ke cell-edge ke tukde) chhup jate hain
	var sh = Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float rect_size = 100.0;
uniform float radius = 0.47;
uniform float soft = 0.05;
varying vec2 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float d = distance(local, vec2(rect_size * 0.5)) / rect_size;
	c.a *= 1.0 - smoothstep(radius - soft, radius, d);
	COLOR = c;
}
"""
	var mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("rect_size", s)
	mat.set_shader_parameter("radius", AWARD_BG_MASK_R)
	mat.set_shader_parameter("soft", AWARD_BG_MASK_SOFT)
	anim.material = mat
	add_child(anim)

	var show_frame = func(f: float):
		var i = clampi(int(f), 0, AWARD_BG_FRAMES - 1)
		atlas.region = Rect2((i % AWARD_BG_COLUMNS) * px, (i / AWARD_BG_COLUMNS) * px, px, px)

	var t = anim.create_tween().set_loops()
	t.tween_method(show_frame, 0.0, float(AWARD_BG_FRAMES), AWARD_BG_SECONDS)
# ---------------------------------------------------------------
# Award celebration popup
# ---------------------------------------------------------------

func _celebrate_later() -> void:
	await get_tree().create_timer(0.45).timeout   # screen fade-in ke baad
	if is_inside_tree():
		Analytics.track("daily_month_award_shown", {"month": viewed_month, "year": viewed_year})
		MonthAwardPopup.open(self, viewed_month, viewed_year)

# Sprite sheet animation banata hai (loop = true to chalta rahega, warna ek baar chalke hide)
# frame_size = sheet ke ek frame ka size (square ya rectangle), sz = screen par kitna bada dikhe
func _make_sheet_anim(parent: Control, sheet_path: String, frames: int, columns: int, frame_size: Vector2, center: Vector2, sz: Vector2, seconds: float, loop: bool) -> TextureRect:
	if not ResourceLoader.exists(sheet_path):
		push_warning("DailyChallenge: %s missing - animation skipped" % sheet_path)
		return null
	var atlas = AtlasTexture.new()
	atlas.atlas = load(sheet_path)
	atlas.region = Rect2(Vector2.ZERO, frame_size)

	var anim = TextureRect.new()
	anim.texture = atlas
	anim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	anim.stretch_mode = TextureRect.STRETCH_SCALE
	anim.size = sz
	anim.position = center - anim.size / 2.0
	anim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(anim)

	var show_frame = func(f: float):
		var i = clampi(int(f), 0, frames - 1)
		atlas.region = Rect2(Vector2((i % columns) * frame_size.x, (i / columns) * frame_size.y), frame_size)

	var t = anim.create_tween()
	if loop:
		t.set_loops()
	t.tween_method(show_frame, 0.0, float(frames), seconds)
	if not loop:
		t.tween_callback(anim.hide)
	return anim

func _show_award_celebration() -> void:
	if _celebrating:
		return
	_celebrating = true
	Analytics.track("daily_month_award_shown", {"month": viewed_month, "year": viewed_year})

	var vw = size.x
	var vh = size.y
	var cx = vw / 2.0
	var cy = vh * 0.40
	var award_sz = 150.0 * u

	var overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP     # piche ke buttons block
	overlay.z_index = 100
	add_child(overlay)

	# ---- 1) Blur: piche ki screen ko blur karta hai ----
	var blur = ColorRect.new()
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh = Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float lod : hint_range(0.0, 5.0) = 0.0;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb;
	COLOR = vec4(c, COLOR.a);
}
"""
	var mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("lod", 0.0)
	blur.material = mat
	overlay.add_child(blur)
	var bt = blur.create_tween()
	bt.tween_method(func(v: float): mat.set_shader_parameter("lod", v), 0.0, BLUR_LOD, 0.45)

	# ---- 2) Dim: blur ke upar halka andhera (blur na chale to bhi achha dikhe) ----
	var dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.08, 0.04, 0.0, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	dim.create_tween().tween_property(dim, "color:a", DIM_ALPHA, 0.45)

	# ---- 3) Award ke peeche glow (cutestar sheet loop me) ----
	_make_sheet_anim(overlay, AWARD_BG_SHEET, AWARD_BG_FRAMES, AWARD_BG_COLUMNS,
		Vector2(AWARD_BG_FRAME_PX, AWARD_BG_FRAME_PX),
		Vector2(cx, cy), Vector2.ONE * award_sz * 1.8, AWARD_BG_SECONDS, true)

	# ---- 4) Award image: pop-in ----
	var award := TextureRect.new()
	var apath = "res://images/award/award%d.png" % viewed_month
	if ResourceLoader.exists(apath):
		award.texture = load(apath)
	award.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	award.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	award.mouse_filter = Control.MOUSE_FILTER_IGNORE
	award.size = Vector2(award_sz, award_sz)
	award.position = Vector2(cx, cy) - award.size / 2.0
	award.pivot_offset = award.size / 2.0
	award.scale = Vector2.ZERO
	award.rotation_degrees = -12.0
	overlay.add_child(award)

	var pop = award.create_tween().set_parallel(true)
	pop.tween_property(award, "scale", Vector2.ONE, 0.6).set_delay(0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(award, "rotation_degrees", 0.0, 0.6).set_delay(0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.chain().tween_callback(func():
		if not is_instance_valid(award):
			return
		var idle = award.create_tween().set_loops()
		idle.tween_property(award, "scale", Vector2(1.04, 1.04), 0.8).set_trans(Tween.TRANS_SINE)
		idle.tween_property(award, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)
	)

	# ---- 5) Success lottie (confetti etc.) award ke upar, award pop hote hi ----
	var success_holder = Control.new()
	success_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	success_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(success_holder)
	get_tree().create_timer(0.35).timeout.connect(func():
		if is_instance_valid(success_holder):
			# confetti poori width me; height frame ke ratio se. Ye loop hone wali animation hai (seamless)
			_make_sheet_anim(success_holder, SUCCESS_SHEET, SUCCESS_FRAMES, SUCCESS_COLUMNS, SUCCESS_FRAME_SIZE,
				Vector2(cx, vh * 0.42), Vector2(vw, vw * SUCCESS_FRAME_SIZE.y / SUCCESS_FRAME_SIZE.x), SUCCESS_SECONDS, true)
	)

	# ---- 6) Texts ----
	var title = _celebration_label("Congratulations!", int(17.0 * u))
	title.position = Vector2(0, cy + award_sz / 2.0 + 10.0 * u)
	title.size = Vector2(vw, 28.0 * u)
	overlay.add_child(title)

	var sub = _celebration_label("%s Award Unlocked" % MONTH_NAMES[viewed_month - 1], int(11.0 * u))
	sub.position = Vector2(0, title.position.y + 28.0 * u)
	sub.size = Vector2(vw, 20.0 * u)
	overlay.add_child(sub)

	# ---- 7) Continue button (thodi der baad aata hai) ----
	var btn_w = 150.0 * u
	var btn_h = btn_w / 3.5
	var cont = Button.new()
	cont.text = "Continue"
	cont.position = Vector2((vw - btn_w) / 2.0, sub.position.y + 20.0 * u + 24.0 * u)
	cont.size = Vector2(btn_w, btn_h)
	cont.focus_mode = Control.FOCUS_NONE
	var csb: StyleBox
	if ResourceLoader.exists(PLAY_BG_PATH):
		var tsb = StyleBoxTexture.new()
		tsb.texture = load(PLAY_BG_PATH)
		csb = tsb
	else:
		csb = UiKit.make_main_button_stylebox(UiKit.THEME_ACCENT)
	for state in ["normal", "hover", "pressed", "focus"]:
		cont.add_theme_stylebox_override(state, csb)
	cont.add_theme_font_override("font", load(FONT_PATH))
	cont.add_theme_font_size_override("font_size", int(17.0 * u))
	cont.add_theme_color_override("font_color", Color(1, 1, 1))
	cont.add_theme_color_override("font_outline_color", Color("#3F5E2C"))
	cont.add_theme_constant_override("outline_size", int(5.0 * u))
	cont.pressed.connect(func(): _close_celebration(overlay))
	overlay.add_child(cont)

	# title / sub / button ko fade-in
	for n in [title, sub, cont]:
		n.modulate.a = 0.0
		n.create_tween().tween_property(n, "modulate:a", 1.0, 0.35).set_delay(0.9)

func _celebration_label(text: String, px: int) -> Label:
	var l = Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", load(FONT_PATH))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", BROWN)
	l.add_theme_constant_override("outline_size", int(max(6.0, 4.0 * u)))
	return l

func _close_celebration(overlay: Control) -> void:
	if not is_instance_valid(overlay):
		return
	var t = overlay.create_tween()
	t.tween_property(overlay, "modulate:a", 0.0, 0.25)
	t.tween_callback(func():
		overlay.queue_free()
		_celebrating = false
	)

func _is_month_fully_complete() -> bool:
	var days = _days_in_month(viewed_year, viewed_month)
	if days <= 0 or completed_dates.is_empty():
		return false
	for d in range(1, days + 1):
		if not completed_dates.has("%04d-%02d-%02d" % [viewed_year, viewed_month, d]):
			return false
	return true

func _days_in_month(year: int, month: int) -> int:
	var next_month = month + 1
	var next_year = year
	if next_month > 12:
		next_month = 1
		next_year += 1
	var first_of_next = Time.get_unix_time_from_datetime_string("%04d-%02d-01 00:00:00" % [next_year, next_month])
	var first_of_this = Time.get_unix_time_from_datetime_string("%04d-%02d-01 00:00:00" % [year, month])
	return int(round((first_of_next - first_of_this) / 86400.0))

func _rebuild_grid():
	for c in grid.get_children():
		c.queue_free()
	day_buttons.clear()

	var days = _days_in_month(viewed_year, viewed_month)
	for d in range(1, days + 1):
		var date_str = "%04d-%02d-%02d" % [viewed_year, viewed_month, d]
		grid.add_child(_make_day_cell(d, date_str))
	_refresh_selection_visuals()

func _make_day_cell(day: int, date_str: String) -> Button:
	var is_completed = completed_dates.has(date_str)
	var is_future = date_str > today_str
	var cell_sz = 37.0 * u

	var btn = Button.new()
	btn.custom_minimum_size = Vector2(cell_sz, cell_sz)
	btn.focus_mode = Control.FOCUS_NONE
	btn.flat = true   # all visuals come from the children below

	var bubble = TextureRect.new()
	bubble.name = "Bubble"
	bubble.set_anchors_preset(Control.PRESET_FULL_RECT)
	bubble.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bubble.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_completed and ResourceLoader.exists(COMPLETE_PATH):
		bubble.texture = load(COMPLETE_PATH)
	elif ResourceLoader.exists(BUBBLE_PATH):
		bubble.texture = load(BUBBLE_PATH)
	btn.add_child(bubble)

	var ring = Panel.new()
	ring.name = "Ring"
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = false
	btn.add_child(ring)

	var num = Label.new()
	num.name = "Num"
	num.set_anchors_preset(Control.PRESET_FULL_RECT)
	num.text = str(day)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	num.add_theme_font_override("font", load(FONT_PATH))
	num.add_theme_font_size_override("font_size", int(14.0 * u))
	num.add_theme_color_override("font_color", Color(1, 1, 1))
	num.add_theme_color_override("font_outline_color", NUM_OUTLINE)
	num.add_theme_constant_override("outline_size", int(max(3.0, 3.5 * u)))
	btn.add_child(num)

	if is_completed:
		btn.disabled = true     # already done, nothing to play
	elif is_future:
		btn.disabled = true
		btn.modulate.a = 0.55   # can't be played yet
	else:
		btn.pressed.connect(func(): _select_date(date_str))

	day_buttons[date_str] = btn
	return btn

func _select_date(date_str: String):
	selected_date = date_str
	Analytics.track("daily_date_select", {"date": date_str})
	_refresh_selection_visuals()

func _refresh_selection_visuals():
	for date_str in day_buttons.keys():
		var btn: Button = day_buttons[date_str]
		var ring: Panel = btn.get_node("Ring")

		if date_str != selected_date:
			ring.visible = false
			continue

		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.set_corner_radius_all(int(btn.custom_minimum_size.x / 2.0))
		sb.set_border_width_all(int(max(3.0, 3.0 * u)))
		sb.border_color = SELECTED_RING
		ring.add_theme_stylebox_override("panel", sb)
		ring.visible = true

func _on_play_pressed():
	var target = selected_date

	if target == "":
		if not completed_dates.has(today_str):
			target = today_str
		else:
			for d in range(1, _days_in_month(viewed_year, viewed_month) + 1):
				var ds = "%04d-%02d-%02d" % [viewed_year, viewed_month, d]
				if ds <= today_str and not completed_dates.has(ds):
					target = ds
					break
			if target == "":
				target = today_str 

	if completed_dates.has(target):
		return 
	Analytics.track("daily_play_click", {
		"date": target,
		"is_today": target == today_str,
		"auto_picked": selected_date == "",
	})
	GameData.is_daily_challenge = true
	GameData.daily_challenge_date = target
	GameData.goto_scene("res://scenes/GameScreen.tscn")
