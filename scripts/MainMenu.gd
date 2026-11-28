extends Control
# Home screen: title, wisdom counter, daily challenge, level button.

var level_btn: Button
var native_slot: Control
var coins_label: Label
var coin_pill: Panel          # coin counter (top-right); daily gift ke coins yahi tak udkar aate hain
var gift_btn: Button
var sale_btn: Button
var _gift_tween: Tween
var _sale_tween: Tween
var _gift_busy := false

# Top-bar button art (put these PNGs in images/backgrounds/).
const ART_SETTINGS := "res://images/backgrounds/setting.png"
const ART_WORD := "res://images/backgrounds/word.png"
const ART_DRAW := "res://images/backgrounds/draw.png"
const ART_SHOP := "res://images/backgrounds/shop.png"

const COIN_ICON := "res://images/backgrounds/coin.png"

const GIFT_ICON := "res://images/gift/gift.png"
const GIFT_PREFS := "user://gift_icon.cfg"

const SALE_ICON := "res://images/sales/main.png"
const SALE_ICON_W := 100.0     # sale icon width (bada number = bada icon)

const FONT_SEMIBOLD := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-SemiBold.ttf"

const TITLE_Y := 8.0
const SUB_Y := 54.0
const SUB_FONT_SIZE := 17   # subtitle text size

const TITLE_SHEET := "res://images/backgrounds/Title_sheet.png"
const TITLE_FRAMES := 90       # total frames in the sheet
const TITLE_COLUMNS := 10      # frames per row (10 x 9 grid)
const TITLE_FPS := 30.0
const TITLE_LOOP_START := 35   # intro (pop-in) plays once up to here ...
const TITLE_LOOP_END := 65     # ... then frames 35..65 loop (gentle floating)
const TITLE_W := 480.0         # logo size on screen (square). Bada number = bada logo
const TITLE_OFFSET_Y := 0.0    # + neeche, - upar

func _ready():
	Analytics.screen("main_menu")

	#AdManager.hide_level_banner()
	SaleOffer.register_install()
	_build_ui()
	AdManager.show_banner.call_deferred("main")
	_fade_in()
	_pulse_level_button()
	_add_gift_button()
	_add_sale_button()
	_start_popups.call_deferred()

func _exit_tree() -> void:
	AdManager.hide_banner("main")

func _fade_in():
	modulate.a = 0.0
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.3)

#func _find_notification_popup() -> Node:
	#for n in get_tree().root.find_children("*", "", true, false):
		#var s = n.get_script()
		#if s != null and str(s.resource_path).contains("NotificationPopup"):
			#return n
	#return null


func _start_popups() -> void:
	# 1) Pehle notification/permission popup (band hone tak wait)
	await NotificationPopup.show_if_due(self)
	if not is_inside_tree():
		return
	await get_tree().create_timer(0.4).timeout
	if not is_inside_tree():
		return

	# 2) Uske baad How To Play
	_open_how_to_play()

# Popup due hai ya nahi (agar NotificationPopup me is_due() hai to wahi use hoga)
#func _notification_due() -> bool:
	#if NotificationPopup.has_method("is_due"):
		#return NotificationPopup.is_due()
	#return true   # is_due() nahi hai to hamesha try karo


# Popup aane ka wait (max 2 sec), phir uske band hone ka wait.
#func _wait_notification_closed() -> void:
	#var popup: Node = null
	#for i in range(120):   # ~2 sec
		#await get_tree().process_frame
		#if not is_inside_tree():
			#return
		#popup = _find_notification_popup()
		#if popup != null:
			#break
	#if popup == null:
		#return   # koi popup aaya hi nahi
	#await popup.tree_exited


func _open_how_to_play() -> void:
	if not is_inside_tree() or not HowToPlayPopup.is_due():
		return
	await get_tree().create_timer(0.3).timeout
	if is_inside_tree() and HowToPlayPopup.is_due():
		Analytics.track("how_to_play_open")
		HowToPlayPopup.open(self)

# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	
	SkyScene.build(self, "splash", false)

	var vw = size.x
	var vh = size.y
	var header_top = UiKit.safe_top(self)

	# ---------- Top bar ----------
	var hdr_btn_sz = 104.0
	var hdr_spacing = 116.0

	var more_btn = _art_button(Vector2(20, header_top), hdr_btn_sz, ART_WORD, "...", "res://images/tiles/dot.png")
	more_btn.pressed.connect(func():
		Analytics.track("chapters_click")
		GameData.goto_scene("res://scenes/ChaptersScreen.tscn")
	)
	add_child(more_btn)

	var shop_btn = _art_button(Vector2(20 + hdr_spacing, header_top), hdr_btn_sz, ART_SHOP, "CART", "res://images/tiles/cart.png")
	shop_btn.pressed.connect(func():
		Analytics.track("shop_click")
		GameData.shop_return_scene = ""
		GameData.shop_return_daily_date = ""
		GameData.goto_scene("res://scenes/ShopScreen.tscn")
	)
	add_child(shop_btn)

	var settings_btn = _art_button(Vector2(20 + hdr_spacing * 2, header_top), hdr_btn_sz, ART_SETTINGS, "SET", "res://images/tiles/settings.png")
	settings_btn.pressed.connect(func():
		Analytics.track("settings_click")
		SettingsPopup.open(self)
	)
	add_child(settings_btn)

	# Right: coin pill
	_add_coin_pill(vw, header_top, hdr_btn_sz)

	var logo_y = header_top + hdr_btn_sz + UiKit.dy(self, 50.0) + TITLE_OFFSET_Y
	if not _add_title_animation(vw, logo_y):
		_add_static_logo(vw, logo_y)

	# ---------- Title ----------
	var title = Label.new()
	title.text = ""
	title.position = Vector2(0, UiKit.y(self, 320))
	title.size = Vector2(vw, 70)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	title.add_theme_color_override("font_outline_color", Color(0.2, 0.3, 0.6))
	title.add_theme_constant_override("outline_size", 6)
	add_child(title)

	# ---------- Daily challenge ----------
	var btn_w = min(560.0, vw - 60.0)
	var ch_h = 120.0
	var ch_y = UiKit.y(self, 750.0)

	var challenge_btn = Button.new()
	challenge_btn.text = ""
	challenge_btn.position = Vector2((vw - btn_w) / 2.0, ch_y)
	challenge_btn.size = Vector2(btn_w, ch_h)
	challenge_btn.focus_mode = Control.FOCUS_NONE
	var csb: StyleBox = UiKit.make_main_button_stylebox(UiKit.THEME_PANEL)
	var daily_bg_path = "res://images/backgrounds/dailybtn.png"
	if ResourceLoader.exists(daily_bg_path):
		var dsb = StyleBoxTexture.new()
		dsb.texture = load(daily_bg_path)
		dsb.texture_margin_left = 60
		dsb.texture_margin_right = 60
		csb = dsb
	for state in ["normal", "hover", "pressed", "focus"]:
		challenge_btn.add_theme_stylebox_override(state, csb)
	challenge_btn.pressed.connect(func():
		Analytics.track("daily_challenge_click")
		GameData.goto_scene("res://scenes/DailyChallengeCalendarScreen.tscn")
	)
	add_child(challenge_btn)

	# Right side: ">>" arrow (backarrow.png), vertically centred
	var arrow_w = 44.0
	var arrow_h = arrow_w * 512.0 / 717.0
	var arrow_x = btn_w - 30.0 - arrow_w
	var arrow_path = "res://images/backgrounds/backarrow.png"
	if ResourceLoader.exists(arrow_path):
		var arrow = TextureRect.new()
		arrow.texture = load(arrow_path)
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.position = Vector2(arrow_x, (ch_h - arrow_h) / 2.0)
		arrow.size = Vector2(arrow_w, arrow_h)
		challenge_btn.add_child(arrow)

	# Gift art (gift.png), left of the arrow, sticking out above the button
	var gift_w = 140.0
	var gift_h = gift_w * 512.0 / 630.0
	var gift_x = arrow_x - 6.0 - gift_w
	var gift_path = "res://images/backgrounds/gift.png"
	if ResourceLoader.exists(gift_path):
		var gift = TextureRect.new()
		gift.texture = load(gift_path)
		gift.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gift.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gift.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gift.position = Vector2(gift_x, -40.0)  # negative y = pops out above the button
		gift.size = Vector2(gift_w, gift_h)
		challenge_btn.add_child(gift)

	# SemiBold font for both texts on this card.
	var semibold_font: Font = null
	if ResourceLoader.exists(FONT_SEMIBOLD):
		semibold_font = load(FONT_SEMIBOLD)

	# Title
	var ch_title = Label.new()
	ch_title.text = "Daily Challenge"
	ch_title.position = Vector2(52, TITLE_Y)
	ch_title.size = Vector2(gift_x - 52, 44)
	ch_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if semibold_font:
		ch_title.add_theme_font_override("font", semibold_font)
	ch_title.add_theme_font_size_override("font_size", 32)
	ch_title.add_theme_color_override("font_color", Color(1, 1, 1))
	ch_title.add_theme_color_override("font_outline_color", Color(0.25, 0.13, 0.05))
	ch_title.add_theme_constant_override("outline_size", 5)
	challenge_btn.add_child(ch_title)

	# Subtitle under the title
	var ch_sub = Label.new()
	ch_sub.text = "Complete today's challenge and\nwin amazing rewards"
	ch_sub.position = Vector2(52, SUB_Y)
	ch_sub.size = Vector2(gift_x - 52, 48)
	ch_sub.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	ch_sub.add_theme_constant_override("line_spacing", -6)
	ch_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if semibold_font:
		ch_sub.add_theme_font_override("font", semibold_font)
	ch_sub.add_theme_font_size_override("font_size", SUB_FONT_SIZE)
	ch_sub.add_theme_color_override("font_color", Color(1, 0.95, 0.85))
	ch_sub.add_theme_color_override("font_outline_color", Color(0.25, 0.13, 0.05, 0.8))
	ch_sub.add_theme_constant_override("outline_size", 3)
	challenge_btn.add_child(ch_sub)

	# ---------- Level button ----------
	var lv_w = min(340.0, btn_w)
	var lv_h = 90.0
	if ResourceLoader.exists(UiKit.LEVEL_BUTTON_BG):
		var lv_tex: Texture2D = load(UiKit.LEVEL_BUTTON_BG)
		lv_h = lv_w * float(lv_tex.get_height()) / float(lv_tex.get_width())
	var bottom_reserve = 110.0 * 512.0 / 472.0 + 60.0
	var lv_y = min(ch_y + ch_h + UiKit.dy(self, 30.0), vh - bottom_reserve - lv_h)
	level_btn = Button.new()
	level_btn.position = Vector2((vw - lv_w) / 2.0, lv_y)
	level_btn.custom_minimum_size = Vector2(lv_w, lv_h)
	level_btn.size = Vector2(lv_w, lv_h)
	level_btn.focus_mode = Control.FOCUS_NONE
	level_btn.pivot_offset = Vector2(lv_w / 2.0, lv_h / 2.0)
	var lv_label_text = "LEVEL " + str(GameData.max_level)
	if ResourceLoader.exists(UiKit.LEVEL_BUTTON_BG):
		var empty = StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			level_btn.add_theme_stylebox_override(state, empty)
		var lv_img = TextureRect.new()
		lv_img.texture = load(UiKit.LEVEL_BUTTON_BG)
		lv_img.set_anchors_preset(Control.PRESET_FULL_RECT)
		lv_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lv_img.stretch_mode = TextureRect.STRETCH_SCALE
		lv_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		level_btn.add_child(lv_img)
		var lv_lbl = Label.new()
		lv_lbl.text = lv_label_text
		lv_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		lv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lv_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lv_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lv_lbl.add_theme_font_override("font", load("res://fonts/Baloo_Bhai_2/static/BalooBhai2-ExtraBold.ttf"))
		lv_lbl.add_theme_font_size_override("font_size", 48)
		lv_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
		lv_lbl.add_theme_color_override("font_outline_color", Color("#3F5E2C"))
		lv_lbl.add_theme_constant_override("outline_size", 12)
		level_btn.add_child(lv_lbl)
	else:
		level_btn.text = lv_label_text
		var lsb = UiKit.make_level_button_stylebox(UiKit.THEME_ACCENT)
		for state in ["normal", "hover", "pressed", "focus"]:
			level_btn.add_theme_stylebox_override(state, lsb)
		level_btn.add_theme_font_size_override("font_size", 48)
		level_btn.add_theme_color_override("font_color", Color(1, 1, 1))
		level_btn.add_theme_color_override("font_outline_color", Color("#3F5E2C"))
		level_btn.add_theme_constant_override("outline_size", 12)
	level_btn.pressed.connect(_on_level_pressed)
	add_child(level_btn)

	# ---------- Bottom row: profile (left) / leaderboard (right) ----------
	var corner_w = 110.0
	var corner_h = corner_w * 512.0 / 472.0
	var bottom_y = vh - corner_h - 40 - 100   # 100 = banner ki jagah

	var profile_btn = UiKit.make_image_button(Vector2(20, bottom_y), corner_w, "res://images/backgrounds/profile.png", "P")
	profile_btn.size = Vector2(corner_w, corner_h)
	profile_btn.custom_minimum_size = Vector2(corner_w, corner_h)
	profile_btn.pressed.connect(func():
		Analytics.track("profile_click")
		GameData.goto_scene("res://scenes/ProfileScreen.tscn")
	)
	add_child(profile_btn)

	var leaderboard_btn = UiKit.make_image_button(Vector2(vw - 20 - corner_w, bottom_y), corner_w, "res://images/backgrounds/rank.png", "RANK")
	leaderboard_btn.size = Vector2(corner_w, corner_h)
	leaderboard_btn.custom_minimum_size = Vector2(corner_w, corner_h)
	leaderboard_btn.pressed.connect(func():
		Analytics.track("leaderboard_click")
		GameData.goto_scene("res://scenes/LeaderboardScreen.tscn")
	)
	add_child(leaderboard_btn)

# 39964 -> "39.9K", 1250000 -> "1.2M", 500 -> "500"
func _format_coins(n: int) -> String:
	if n < 1000:
		return str(n)
	var unit = "K"
	var base = 100.0
	if n >= 1000000:
		unit = "M"
		base = 100000.0
	var t = floori(n / base)          # 39964 -> 399
	var s = str(t / 10)               # "39"
	if t % 10 != 0:
		s += "." + str(t % 10)        # "39.9"
	return s + unit
# ---------------------------------------------------------------------------
# Coin pill (top right)
# ---------------------------------------------------------------------------

func _add_coin_pill(vw: float, top: float, btn_h: float) -> void:
	var pill_h = 76.0
	var icon_sz = pill_h + 8.0
	var font_size = 32

	var txt = _format_coins(int(GameData.coins))
	var font: Font = ThemeDB.fallback_font
	var text_w = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pill_w = icon_sz + text_w + 28.0
	pill_w = clampf(pill_w, 130.0, vw * 0.5)

	var pill = Panel.new()
	coin_pill = pill
	pill.position = Vector2(vw - 20 - pill_w, top + (btn_h - pill_h) / 2.0)
	pill.size = Vector2(pill_w, pill_h)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color("154A6E")
	sb.set_corner_radius_all(int(pill_h / 2))
	sb.anti_aliasing = true
	pill.add_theme_stylebox_override("panel", sb)
	add_child(pill)

	if ResourceLoader.exists(COIN_ICON):
		var ic = TextureRect.new()
		ic.texture = load(COIN_ICON)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.position = Vector2(-6, (pill_h - icon_sz) / 2.0)
		ic.size = Vector2(icon_sz, icon_sz)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(ic)

	coins_label = Label.new()
	coins_label.text = txt
	coins_label.position = Vector2(icon_sz - 4, 0)
	coins_label.size = Vector2(pill_w - icon_sz - 12, pill_h)
	coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coins_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coins_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coins_label.add_theme_font_size_override("font_size", font_size)
	coins_label.add_theme_color_override("font_color", Color(1, 1, 1))
	coins_label.add_theme_constant_override("outline_size", 0)
	pill.add_child(coins_label)

	# coin pill pe click -> ShopScreen khulega
	var coin_btn := Button.new()
	coin_btn.flat = true
	coin_btn.focus_mode = Control.FOCUS_NONE
	coin_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	coin_btn.position = Vector2(-6, 0)
	coin_btn.size = Vector2(pill_w + 6, pill_h)
	coin_btn.pressed.connect(func():
		Analytics.track("coin_pill_click")
		GameData.shop_return_scene = ""
		GameData.shop_return_daily_date = ""
		GameData.goto_scene("res://scenes/ShopScreen.tscn")
	)
	pill.add_child(coin_btn)
	UiKit.add_press_bounce(coin_btn)

func _add_title_animation(vw: float, y: float) -> bool:
	if not ResourceLoader.exists(TITLE_SHEET):
		push_warning("MainMenu: %s missing - using static logo" % TITLE_SHEET)
		return false
	var sheet: Texture2D = load(TITLE_SHEET)
	if sheet == null or sheet.get_width() <= 0:
		return false

	var rows = int(ceil(TITLE_FRAMES / float(TITLE_COLUMNS)))
	var fw = float(sheet.get_width()) / TITLE_COLUMNS
	var fh = float(sheet.get_height()) / rows

	var atlas = AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(0, 0, fw, fh)

	var logo = TextureRect.new()
	logo.texture = atlas
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.size = Vector2(TITLE_W, TITLE_W * fh / fw)
	logo.position = Vector2((vw - logo.size.x) / 2.0, y)
	add_child(logo)

	var show_frame = func(f: float):
		var i = clampi(int(f), 0, TITLE_FRAMES - 1)
		atlas.region = Rect2((i % TITLE_COLUMNS) * fw, (i / TITLE_COLUMNS) * fh, fw, fh)

	var intro = logo.create_tween()
	intro.tween_method(show_frame, 0.0, float(TITLE_LOOP_START), TITLE_LOOP_START / TITLE_FPS)
	
	intro.finished.connect(func():
		if not is_instance_valid(logo):
			return
		var idle = logo.create_tween().set_loops()
		idle.tween_method(show_frame, float(TITLE_LOOP_START), float(TITLE_LOOP_END), (TITLE_LOOP_END - TITLE_LOOP_START) / TITLE_FPS)
	)
	return true

func _add_static_logo(vw: float, y: float) -> void:
	var logo_path = "res://images/backgrounds/home.png"
	if not ResourceLoader.exists(logo_path):
		return
	var logo_tex: Texture2D = load(logo_path)
	var tex_w = max(float(logo_tex.get_width()), 1.0)
	var logo_w = min(vw * 0.78, 620.0)
	var logo_h = logo_w * float(logo_tex.get_height()) / tex_w
	var logo = TextureRect.new()
	logo.texture = logo_tex
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.position = Vector2((vw - logo_w) / 2.0, y)
	logo.size = Vector2(logo_w, logo_h)
	add_child(logo)

func _art_button(pos: Vector2, w: float, art_path: String, fb_text: String, fb_icon: String = "") -> Button:
	if ResourceLoader.exists(art_path):
		var tex: Texture2D = load(art_path)
		var h = w * float(tex.get_height()) / max(float(tex.get_width()), 1.0)
		var b = UiKit.make_image_button(pos, w, art_path, fb_text)
		b.size = Vector2(w, h)
		b.custom_minimum_size = Vector2(w, h)
		return b
	var fb = UiKit.make_plate_button(fb_text, pos, w, fb_icon, UiKit.PLATE_ICON_FRAC)
	fb.add_theme_font_size_override("font_size", 16)
	return fb

# ---------------------------------------------------------------------------
# Remove Ads Sale icon (above the gift icon)
# ---------------------------------------------------------------------------

func _add_sale_button():
	if not SaleOffer.is_active():
		return
	if not ResourceLoader.exists(SALE_ICON):
		return

	var tex: Texture2D = load(SALE_ICON)
	var vw = size.x
	var sw = SALE_ICON_W
	var sh = sw * float(tex.get_height()) / max(float(tex.get_width()), 1.0)
	var sy = UiKit.y(self, 590.0) - sh - 24.0     # gift icon ke upar; number badlo to upar/neeche

	sale_btn = UiKit.make_image_button(Vector2(vw - 20 - sw, sy), sw, SALE_ICON, "SALE")
	sale_btn.size = Vector2(sw, sh)
	sale_btn.custom_minimum_size = Vector2(sw, sh)
	sale_btn.pivot_offset = Vector2(sw / 2.0, sh / 2.0)
	sale_btn.pressed.connect(_on_sale_pressed)
	add_child(sale_btn)

	# halka bada-chhota hona, taaki user ka dhyan jaye
	_sale_tween = create_tween().set_loops()
	_sale_tween.tween_property(sale_btn, "scale", Vector2(1.06, 1.06), 0.6).set_trans(Tween.TRANS_SINE)
	_sale_tween.tween_property(sale_btn, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)


func _on_sale_pressed():
	Analytics.track("sale_click")
	var before = get_children()
	RemoveAdsPopup.open(self)

	for c in get_children():
		if before.has(c):
			continue
		var s = c.get_script()
		if s != null and str(s.resource_path).ends_with("RemoveAdsPopup.gd"):
			c.tree_exited.connect(_on_sale_popup_closed)
			break

func _on_sale_popup_closed():
	var removed = GameData.get("ads_removed") == true
	Analytics.track("sale_popup_closed", {"ads_removed": removed})
	if not SaleOffer.TEST_MODE and removed:
		_hide_sale_button()

func _hide_sale_button():
	if _sale_tween:
		_sale_tween.kill()
		_sale_tween = null
	if sale_btn and is_instance_valid(sale_btn):
		sale_btn.queue_free()
	sale_btn = null

func _gift_claimed_today() -> bool:
	var cf = ConfigFile.new()
	if cf.load(GIFT_PREFS) != OK:
		return false
	return str(cf.get_value("gift", "claimed_date", "")) == Time.get_date_string_from_system()

func _mark_gift_claimed_today() -> void:
	var cf = ConfigFile.new()
	cf.load(GIFT_PREFS)
	cf.set_value("gift", "claimed_date", Time.get_date_string_from_system())
	cf.save(GIFT_PREFS)

func _add_gift_button():
	if _gift_claimed_today():
		return
	if not ResourceLoader.exists(GIFT_ICON):
		return

	var tex: Texture2D = load(GIFT_ICON)
	var vw = size.x
	var gw = 130.0
	var gh = gw * float(tex.get_height()) / max(float(tex.get_width()), 1.0)
	var gy = UiKit.y(self, 590.0)     # upar/neeche karna ho to ye number badlo

	gift_btn = UiKit.make_image_button(Vector2(vw - 20 - gw, gy), gw, GIFT_ICON, "GIFT")
	gift_btn.size = Vector2(gw, gh)
	gift_btn.custom_minimum_size = Vector2(gw, gh)
	gift_btn.pressed.connect(_on_gift_pressed)
	add_child(gift_btn)

	# halka up-down hilna, taaki user ko tap karne ka hint mile
	_gift_tween = create_tween().set_loops()
	_gift_tween.tween_property(gift_btn, "position:y", gy - 8.0, 0.7).set_trans(Tween.TRANS_SINE)
	_gift_tween.tween_property(gift_btn, "position:y", gy, 0.7).set_trans(Tween.TRANS_SINE)


func _on_gift_pressed():
	if _gift_busy:
		return
	_gift_busy = true
	Analytics.track("gift_click")

	var before = get_children()
	# coin_pill = jahan coins udkar jayenge; callback har coin land hone par label update karta hai
	DailyGiftPopup.open_if_due(self, coin_pill, func(total): coins_label.text = _format_coins(total))

	await get_tree().process_frame
	await get_tree().process_frame

	var popup: Node = null
	for c in get_children():
		if before.has(c):
			continue
		var s = c.get_script()
		if s != null and str(s.resource_path).ends_with("DailyGiftPopup.gd"):
			popup = c
			break

	if popup == null:
		_mark_gift_claimed_today()
		_hide_gift_button()
		_gift_busy = false
	else:
		popup.tree_exited.connect(_on_gift_popup_closed)

func _on_gift_popup_closed():
	Analytics.track("gift_popup_closed")
	_mark_gift_claimed_today()
	_hide_gift_button()
	_gift_busy = false

func _hide_gift_button():
	if _gift_tween:
		_gift_tween.kill()
		_gift_tween = null
	if gift_btn and is_instance_valid(gift_btn):
		gift_btn.queue_free()
	gift_btn = null

func _pulse_level_button():
	var t = create_tween()
	t.set_loops()
	t.tween_property(level_btn, "scale", Vector2(1.04, 1.04), 0.6).set_trans(Tween.TRANS_SINE)
	t.tween_property(level_btn, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)


func _on_level_pressed():
	Analytics.track("level_button_click", {"level": GameData.max_level})
	GameData.level = GameData.max_level
	GameData.goto_scene("res://scenes/GameScreen.tscn")
