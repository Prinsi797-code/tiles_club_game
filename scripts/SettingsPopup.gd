class_name SettingsPopup
extends Control

const ToggleSwitchScript := preload("res://scripts/ToggleSwitch.gd")

const FONT_BOLD := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf"

const HEADER_IMG := "res://images/backgrounds/settinghead.png"   # 1128x376
const HEADER_ASPECT := 376.0 / 1128.0
const CARD_BG := Color("FBEBD1")
const HEADER_W_FRAC := 0.80     # header width / card width
const HEADER_UP_FRAC := 0.70     # header ka kitna hissa card ke UPAR nikla rahe
const HEADER_X_OFFSET := 0.0     # + = right, - = left (header width ka fraction)
const HEADER_LIFT := 0.0         # ref px, zyada = header aur upar
const MAX_W_BY_H := 0.50       # card width <= screen height * 0.50 (iPad par chhota karta hai)
const CLOSE_SIZE_FRAC := 0.14  # X ki size = card width * 0.10 (dono popups me same)
const TOP_FRAC := 100.0 / 512.0
const BOTTOM_FRAC := 30.0 / 512.0

const CLOSE_IMG := "res://images/backgrounds/close.png"
const MUSIC_IMG := "res://images/backgrounds/music.png"
const SOUND_IMG := "res://images/backgrounds/sound.png"
const VIBRATE_IMG := "res://images/backgrounds/vibrate.png"
const TILES_IMG := "res://images/backgrounds/tiles.png"
const NEXT_IMG := "res://images/backgrounds/popupnext.png"
const NEXT_IMG_FALLBACK := "res://images/backgrounds/next.png"
const GOOGLE_BG_IMG := "res://images/backgrounds/googlebg.png"   # 2775x512 pill
const GOOGLE_IMG := "res://images/backgrounds/google.png"
const APPLE_IMG := "res://images/backgrounds/apple.png"
const LEVEL_BTN_IMG := "res://images/backgrounds/level.png"      # Sync Now button bg
const AVATAR_IMG := "res://images/backgrounds/avatar.png"        # default profile pic (apna path daalo)

const INK := Color("743D1B")
const INK_SOFT := Color("A8754F")
const BORDER := Color("E9DABD")
const ROW_BG := Color("FFF8EA")
const ROW_EDIT_BG := Color("FFFDF7")       # Edit Tileset row background
const ROW_EDIT_BORDER := Color("3A8EE6")   # blue border like the design
const BTN_BORDER := Color("D9A066")        # Logout / Delete border
const BTN_BG := Color("FBEBD1")            # Logout / Delete background
const BADGE_BG := Color("FCF3E0")          # Google / Apple badge circle background
const DELETE_COL := Color("E3131B")
const ERROR_COL := Color(0.7, 0.2, 0.15)
const OK_COL := Color(0.2, 0.5, 0.3)
const BLAST_H := 120.0

const ICON_ON := Color(1, 1, 1, 1)
const ICON_OFF := Color(0.55, 0.55, 0.55, 0.8)

# ---- layout, in "reference pixels" (card is REF_W wide at u = 1) ----
const REF_W := 560.0
const PAD_TOP := 6.0
const ICON_D := 120.0
const CAPTION_H := 30.0
const SWITCH_W := 80.0
const SWITCH_H := 42.0
const ICON_BLOCK_H := 218.0
const GAP := 16.0
const ROW_H := 140.0
const ACCOUNT_H := 236.0          # Google + Apple buttons
const ACCOUNT_H_COMPACT := 130.0  # only the Google button (Android)
const ACCOUNT_H_LOGGED := 296.0   # logged-in card
const STATUS_H := 30.0
const PAD_BOTTOM := 40.0
# X sits this many ref px above the banner bottom (same look as TilesPopup)
const CLOSE_DROP := 75.0
const SIDE_FRAC := 0.07   # left/right margin as a fraction of card width
const PRIVACY_URL_ANDROID := "https://sites.google.com/view/tile-club-kivoxa-game/home"
const PRIVACY_URL_IOS := "https://tileclubgames.blogspot.com/2026/10/privacy-policy.html"
const PRIVACY_H := 44.0   # privacy link row ki height (ref px)
const PRIVACY_COL := Color("3A8EE6")
var card_w: float
var card_h: float
var top_h: float
var u: float = 1.0
var side: float
var usable_w: float
var account_h: float = ACCOUNT_H   # in reference pixels

var _font: Font
var _card: Control
var _first_build := true
var _rebuild_queued := false

# Account panel
var account_box: Control
var status_lbl: Label
var _busy := false
var _confirm_delete := false
var _status_text := ""
var _status_error := false


static func open(parent_screen: Control) -> SettingsPopup:
	var popup = SettingsPopup.new()
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.z_index = 4096
	parent_screen.add_child(popup)
	return popup


func _ready():
	_font = UiKit.get_popup_font()
	CloudSync.login_finished.connect(_on_cloud_login_finished)
	# Rotate / resize (iPad split view, foldables...) -> lay out again.
	get_viewport().size_changed.connect(_queue_rebuild)
	modulate.a = 0.0
	_build_ui()
	Analytics.screen("settings_popup")
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.2)

func _queue_rebuild():
	if _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()

func _privacy_url() -> String:
	var is_ios := OS.get_name() == "iOS"
	var key := "privacy_policy_ios" if is_ios else "privacy_policy_android"
	var remote: String = RemoteConfig.get_id(key).strip_edges()
	if remote.begins_with("http"):
		return remote
	return PRIVACY_URL_IOS if is_ios else PRIVACY_URL_ANDROID
	
func _rebuild():
	_rebuild_queued = false
	if not is_inside_tree():
		return
	_build_ui()

func _close():
	var t = create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.15)
	t.finished.connect(func(): queue_free())


# ---------------------------------------------------------------
# Layout
# ---------------------------------------------------------------

func _compute_layout():
	var vp = get_viewport_rect().size
	var w = UiKit.popup_card_width(vp)
	w = min(w, vp.y * MAX_W_BY_H)
	var card_w_base = w   # height clamp se pehle ki width, dono popups me same rahegi
	var header_h_ref = REF_W * HEADER_W_FRAC * HEADER_ASPECT
	# card ke andar header ka neeche wala hissa
	var top_ref = header_h_ref * (1.0 - HEADER_UP_FRAC) + 10.0
	account_h = _account_h_ref()
	var h_ref = top_ref + PAD_TOP + ICON_BLOCK_H + GAP + ROW_H + GAP + BLAST_H + GAP + account_h + STATUS_H + PRIVACY_H + PAD_BOTTOM
	# header upar nikla hua hai, uski height bhi screen me fit honi chahiye
	var total_ref = h_ref + header_h_ref * HEADER_UP_FRAC
	var max_h = vp.y * 0.92
	if total_ref * (w / REF_W) > max_h:
		w = max_h * REF_W / total_ref
	u = w / REF_W
	card_w = card_w_base * UiKit.POPUP_SHRINK
	top_h = top_ref * u
	card_h = h_ref * u
	# Contents keep their ORIGINAL width; only the card got narrower.
	usable_w = w * (1.0 - SIDE_FRAC * 2.0)
	side = (card_w - usable_w) / 2.0


func _account_h_ref() -> float:
	if CloudSync.is_logged_in():
		return ACCOUNT_H_LOGGED
	if CloudSync.apple_available():
		return ACCOUNT_H
	return ACCOUNT_H_COMPACT


func _build_ui():
	for c in get_children():
		c.queue_free()
	_compute_layout()

	var vp = get_viewport_rect().size

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var header_w = card_w * HEADER_W_FRAC
	var header_h = header_w * HEADER_ASPECT
	var header_up = header_h * HEADER_UP_FRAC
	var total_h = card_h + header_up

	var card_panel = Panel.new()
	card_panel.size = Vector2(card_w, card_h)
	card_panel.position = Vector2((vp.x - card_w) / 2.0, (vp.y - total_h) / 2.0 + header_up)
	card_panel.pivot_offset = Vector2(card_w / 2.0, card_h / 2.0)
	var card_sb = StyleBoxFlat.new()
	card_sb.bg_color = CARD_BG
	card_sb.set_corner_radius_all(int(round(44.0 * u)))
	card_sb.anti_aliasing = true
	card_panel.add_theme_stylebox_override("panel", card_sb)
	card_panel.clip_contents = false
	dim.add_child(card_panel)
	_card = card_panel

	# Header image (card ke upar, beech me)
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
			-header_up - HEADER_LIFT * u)
		_card.add_child(header)

	if _first_build:
		_first_build = false
		_card.scale = Vector2(0.85, 0.85)
		var t2 = create_tween()
		t2.tween_property(_card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var y0 = top_h + PAD_TOP * u
	var slot_w = usable_w / 3.0
	_make_toggle_column(0, side + slot_w * 0.5, y0, MUSIC_IMG, GameData.music_on, "Music",
		func(v): SoundManager.set_music_enabled(v))
	_make_toggle_column(1, side + slot_w * 1.5, y0, SOUND_IMG, GameData.sfx_on, "Sound",
		func(v): SoundManager.set_sfx_enabled(v))
	_make_toggle_column(2, side + slot_w * 2.5, y0, VIBRATE_IMG, GameData.vibration_on, "Vibration",
		func(v): SoundManager.set_vibration_enabled(v))

	# ---------- Row 2: Edit Tileset ----------
	var row_y = y0 + ICON_BLOCK_H * u + GAP * u
	_build_tileset_row(row_y)

	# ---------- Row 3: New Blast ----------
	var blast_y = row_y + (ROW_H + GAP) * u
	_build_blast_row(blast_y)

	# ---------- Row 4: Account ----------
	var acc_y = blast_y + (BLAST_H + GAP) * u
	_build_account_panel(acc_y)
	
	# Close (X) - LAST, taaki sabse upar aur tappable rahe
	var x_sz = card_w * CLOSE_SIZE_FRAC
	var x_btn = TextureButton.new()
	if ResourceLoader.exists(CLOSE_IMG):
		x_btn.texture_normal = load(CLOSE_IMG)
	x_btn.ignore_texture_size = true
	x_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	x_btn.size = Vector2(x_sz, x_sz)
	x_btn.position = Vector2(card_w - x_sz * 0.7, -x_sz * 0.45)
	x_btn.focus_mode = Control.FOCUS_NONE
	x_btn.pressed.connect(func():
		Analytics.track("settings_close")
		_close())
	_card.add_child(x_btn)
	UiKit.add_press_bounce(x_btn)

func _label(text: String, px: float, color: Color, h_align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l = Label.new()
	l.text = text
	l.horizontal_alignment = h_align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", maxi(8, int(round(px * u))))
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _round_box(bg: Color, border: Color, border_w: float, radius: float) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(int(round(border_w * u)))
	sb.set_corner_radius_all(int(round(radius * u)))
	sb.anti_aliasing = true
	return sb

func _set_button_styles(b: Button, sb: StyleBox) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, sb)

func _make_toggle_column(_idx: int, cx: float, y0: float, image_path: String,
		initial: bool, caption: String, on_change: Callable) -> void:
	var d = ICON_D * u
	var sw = ToggleSwitchScript.new(initial)
	var icon: Control

	if ResourceLoader.exists(image_path):
		var tb = TextureButton.new()
		tb.texture_normal = load(image_path)
		tb.ignore_texture_size = true
		tb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		tb.focus_mode = Control.FOCUS_NONE
		tb.position = Vector2(cx - d / 2.0, y0)
		tb.size = Vector2(d, d)
		tb.self_modulate = ICON_ON if initial else ICON_OFF
		_card.add_child(tb)
		UiKit.add_press_bounce(tb)
		tb.pressed.connect(func(): sw.set_on(not sw.is_on, true))
		icon = tb
	else:
		var p = Panel.new()
		p.add_theme_stylebox_override("panel", _round_box(Color(0.3, 0.85, 0.45) if initial else Color(0.6, 0.6, 0.62), Color(0, 0, 0, 0.15), 3.0, ICON_D / 2.0))
		p.position = Vector2(cx - d / 2.0, y0)
		p.size = Vector2(d, d)
		_card.add_child(p)
		icon = p

	var cap = _label(caption, 27.0, INK)
	cap.position = Vector2(cx - 80.0 * u, y0 + d + 2.0 * u)
	cap.size = Vector2(160.0 * u, CAPTION_H * u)
	_card.add_child(cap)

	sw.position = Vector2(cx - SWITCH_W * u / 2.0, y0 + d + (2.0 + CAPTION_H + 14.0) * u)
	sw.size = Vector2(SWITCH_W * u, SWITCH_H * u)
	_card.add_child(sw)

	sw.toggled.connect(func(is_on: bool):
		if icon is TextureButton:
			icon.self_modulate = ICON_ON if is_on else ICON_OFF
		elif icon is Panel:
			icon.add_theme_stylebox_override("panel", _round_box(Color(0.3, 0.85, 0.45) if is_on else Color(0.6, 0.6, 0.62), Color(0, 0, 0, 0.15), 3.0, ICON_D / 2.0))
			Analytics.track("setting_toggle", {"setting": caption.to_lower(), "value": is_on})
		on_change.call(is_on)
	)


func _build_tileset_row(row_y: float) -> void:
	var w = usable_w
	var h = ROW_H * u

	var row = Button.new()
	row.focus_mode = Control.FOCUS_NONE
	row.position = Vector2(side, row_y)
	row.size = Vector2(w, h)
	_set_button_styles(row, _round_box(ROW_EDIT_BG, ROW_EDIT_BORDER, 0.0, 34.0))
	_card.add_child(row)
	UiKit.add_press_bounce(row, 0.96)

	var pad = 14.0 * u
	var icon_h = h - pad * 2.0
	var icon_w = icon_h * 596.0 / 512.0
	if ResourceLoader.exists(TILES_IMG):
		var ic = TextureRect.new()
		ic.texture = load(TILES_IMG)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.position = Vector2(pad + 4.0 * u, pad)
		ic.size = Vector2(icon_w, icon_h)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)

	var chev_sz = 36.0 * u
	var text_x = pad + 4.0 * u + icon_w + 14.0 * u
	var text_w = w - text_x - chev_sz - 26.0 * u

	var title = _label("Edit Tileset", 31.0, INK, HORIZONTAL_ALIGNMENT_LEFT)
	title.position = Vector2(text_x, h * 0.5 - 40.0 * u)
	title.size = Vector2(text_w, 40.0 * u)
	row.add_child(title)

	var sub = _label("Choose and customize your tile style", 19.0, INK_SOFT, HORIZONTAL_ALIGNMENT_LEFT)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_constant_override("line_spacing", -int(round(9.0 * u)))
	sub.position = Vector2(text_x, h * 0.5 + 2.0 * u)
	sub.size = Vector2(text_w, 52.0 * u)
	row.add_child(sub)

	var chev_path = NEXT_IMG if ResourceLoader.exists(NEXT_IMG) else NEXT_IMG_FALLBACK
	if ResourceLoader.exists(chev_path):
		var chev = TextureRect.new()
		chev.texture = load(chev_path)
		chev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		chev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chev.position = Vector2(w - 22.0 * u - chev_sz, (h - chev_sz) / 2.0)
		chev.size = Vector2(chev_sz, chev_sz)
		chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(chev)
	else:
		var chev_l = _label(">", 30.0, INK)
		chev_l.position = Vector2(w - 22.0 * u - chev_sz, 0)
		chev_l.size = Vector2(chev_sz, h)
		row.add_child(chev_l)

	row.pressed.connect(func(): TilesPopup.open(self))

func _build_blast_row(row_y: float) -> void:
	var w = usable_w
	var h = BLAST_H * u

	var row = Panel.new()
	row.position = Vector2(side, row_y)
	row.size = Vector2(w, h)
	row.add_theme_stylebox_override("panel", _round_box(ROW_EDIT_BG, BORDER, 3.0, 34.0))
	_card.add_child(row)

	var pad = 24.0 * u
	var sw_w = SWITCH_W * u
	var sw_h = SWITCH_H * u
	var text_w = w - pad * 2.0 - sw_w - 12.0 * u

	var title = _label("New Blast", 31.0, INK, HORIZONTAL_ALIGNMENT_LEFT)
	title.position = Vector2(pad, h * 0.5 - 40.0 * u)
	title.size = Vector2(text_w, 40.0 * u)
	row.add_child(title)

	var sub = _label("Match 2 same tiles to blast them", 19.0, INK_SOFT, HORIZONTAL_ALIGNMENT_LEFT)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.position = Vector2(pad, h * 0.5 + 2.0 * u)
	sub.size = Vector2(text_w, 52.0 * u)
	row.add_child(sub)

	var sw = ToggleSwitchScript.new(GameData.blast_mode)
	sw.position = Vector2(w - pad - sw_w, (h - sw_h) / 2.0)
	sw.size = Vector2(sw_w, sw_h)
	row.add_child(sw)
	sw.toggled.connect(func(is_on: bool):
		GameData.blast_mode = is_on
		GameData.save_game()
		Analytics.track("setting_toggle", {"setting": "new_blast", "value": is_on})
	)
	
func _build_account_panel(top: float) -> void:
	account_box = Control.new()
	account_box.position = Vector2(side, top)
	account_box.size = Vector2(usable_w, account_h * u)
	_card.add_child(account_box)

	status_lbl = _label(_status_text, 16.0, ERROR_COL if _status_error else OK_COL)
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.position = Vector2(side, top + account_h * u)
	status_lbl.size = Vector2(usable_w, STATUS_H * u)
	_card.add_child(status_lbl)

	_build_privacy_link(top + (account_h + STATUS_H) * u)

	_refresh_account()

func _build_privacy_link(y: float) -> void:
	var fsize = maxi(8, int(round(20.0 * u)))

	var rt = RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = false
	rt.scroll_active = false
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.mouse_filter = Control.MOUSE_FILTER_STOP
	rt.add_theme_font_override("normal_font", _font)
	rt.add_theme_font_size_override("normal_font_size", fsize)
	rt.add_theme_color_override("default_color", INK_SOFT)

	var hex = PRIVACY_COL.to_html(false)
	rt.text = "[center]By continuing, you agree to our [color=#%s][url=privacy][u]Privacy Policy[/u][/url][/color][/center]" % hex

	rt.position = Vector2(side, y + 4.0 * u)
	rt.size = Vector2(usable_w, PRIVACY_H * u)
	_card.add_child(rt)

	rt.meta_clicked.connect(func(_meta):
		Analytics.track("privacy_policy_click")
		OS.shell_open(_privacy_url()))
		
func _refresh_account():
	if account_box == null or not is_instance_valid(account_box):
		return
	for c in account_box.get_children():
		c.queue_free()
	_confirm_delete = false

	var w = usable_w

	if CloudSync.is_logged_in():
		_build_logged_in_panel()
	else:
		# googlebg.png is a 2775x512 pill - keep its aspect ratio.
		var btn_h = w * 512.0 / 2775.0
		var show_apple = CloudSync.apple_available()
		var total = btn_h * (2.0 if show_apple else 1.0) + (14.0 * u if show_apple else 0.0)
		var y = max(0.0, (account_h * u - total) / 2.0)

		_social_button("Login with Google", GOOGLE_IMG, GOOGLE_BG_IMG, Color.WHITE, Color("2B2B2B"),
			Vector2(0, y), Vector2(w, btn_h), _on_google_pressed)
		if show_apple:
			y += btn_h + 14.0 * u
			_social_button("Sign in with Apple", APPLE_IMG, "", Color("0B0B0B"), Color.WHITE,
				Vector2(0, y), Vector2(w, btn_h), _on_apple_pressed)


# Logged-in card: avatar + provider badge, title, email, Sync Now, Logout / Delete
func _build_logged_in_panel() -> void:
	var w = usable_w
	var h = account_h * u
	var pad = 16.0 * u

	# Card background (cream rounded box with border)
	var bg = Panel.new()
	bg.add_theme_stylebox_override("panel", _round_box(ROW_BG, BORDER, 3.0, 34.0))
	bg.size = Vector2(w, h)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	account_box.add_child(bg)

	# Avatar + Google/Apple badge
	var av = 100.0 * u
	var is_apple = CloudSync.provider_label().to_lower().contains("apple")
	_add_avatar(Vector2(pad, pad), av, APPLE_IMG if is_apple else GOOGLE_IMG)

	# Text block on the right of the avatar
	var tx = pad + av + 16.0 * u
	var tw = w - tx - pad
	var ty = pad + 8.0 * u
	var email = GameData.account_email if GameData.account_email != "" else GameData.nickname

	_acc_text("Signed in with %s" % CloudSync.provider_label(), Vector2(tx, ty), Vector2(tw, 36.0 * u), 30.0, INK)
	ty += 38.0 * u
	_acc_text(email, Vector2(tx, ty), Vector2(tw, 28.0 * u), 22.0, INK)
	ty += 28.0 * u
	_acc_text("Your progress is saved to your account.", Vector2(tx, ty), Vector2(tw, 26.0 * u), 16.0, INK_SOFT)

	# SYNC NOW (image background)
	var y = pad + av + 12.0 * u
	var inner_w = w - pad * 2.0
	var sync_h = 76.0 * u
	var sync_w = inner_w * 0.88   # 1.0 = poori width; kam karni ho to 0.85 / 0.8 karo
	_image_button("SYNC NOW", LEVEL_BTN_IMG, Vector2(pad + (inner_w - sync_w) / 2.0, y), Vector2(sync_w, sync_h), 28.0, _on_sync_pressed)
	y += sync_h + 10.0 * u

	# Logout / Delete
	var half = (inner_w - 10.0 * u) / 2.0
	var small_h = 58.0 * u
	_acc_button("Logout", Vector2(pad, y), Vector2(half, small_h), BTN_BG, BTN_BORDER, INK, 27.0, _on_logout_pressed)
	var del_btn = _acc_button("Delete", Vector2(pad + half + 10.0 * u, y), Vector2(half, small_h), BTN_BG, BTN_BORDER, DELETE_COL, 27.0, Callable())
	del_btn.pressed.connect(func(): _on_delete_pressed(del_btn))


func _acc_text(text: String, pos: Vector2, sz: Vector2, px: float, color: Color) -> Label:
	var l = _label(text, px, color, HORIZONTAL_ALIGNMENT_LEFT)
	l.position = pos
	l.size = sz
	l.clip_text = true
	account_box.add_child(l)
	return l

func _add_avatar(pos: Vector2, d: float, badge_path: String) -> void:
	var ring = Panel.new()
	ring.add_theme_stylebox_override("panel", _round_box(Color.WHITE, ROW_EDIT_BORDER, 4.0, d / u / 2.0))
	ring.position = pos
	ring.size = Vector2(d, d)
	ring.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW   # circle mask
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	account_box.add_child(ring)

	var tex = _profile_texture()
	if tex != null:
		var pic = TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.add_child(pic)

	# Badge (white circle + google/apple logo)
	var bd = d * 0.36
	var badge = Panel.new()
	badge.add_theme_stylebox_override("panel", _round_box(BADGE_BG, Color(0, 0, 0, 0.15), 2.0, bd / u / 2.0))
	badge.position = pos + Vector2(d - bd * 1.05, d - bd * 1.05)
	badge.size = Vector2(bd, bd)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	account_box.add_child(badge)
	if ResourceLoader.exists(badge_path):
		var lg = TextureRect.new()
		lg.texture = load(badge_path)
		lg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lg.position = Vector2(bd * 0.15, bd * 0.15)
		lg.size = Vector2(bd * 0.7, bd * 0.7)
		lg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(lg)

func _profile_texture() -> Texture2D:
	# Same avatar as the Profile screen (the one chosen in Edit Profile).
	var pid = _effective_portrait()
	if pid != "":
		return load(GameData.get_portrait_image_path(pid))
	if ResourceLoader.exists(AVATAR_IMG):
		return load(AVATAR_IMG)
	return null

func _effective_portrait() -> String:
	var pid = str(GameData.portrait)
	if GameData.is_portrait_ready(pid) and ResourceLoader.exists(GameData.get_portrait_image_path(pid)):
		return pid
	for p in GameData.PORTRAITS:
		if GameData.is_portrait_ready(p) and ResourceLoader.exists(GameData.get_portrait_image_path(p)):
			return str(p)
	return ""

func _image_button(text: String, bg_path: String, pos: Vector2, sz: Vector2, font_px: float, on_press: Callable) -> Button:
	var b = Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = sz
	_set_button_styles(b, StyleBoxEmpty.new())
	account_box.add_child(b)
	UiKit.add_press_bounce(b, 0.96)

	if ResourceLoader.exists(bg_path):
		var bg = TextureRect.new()
		bg.texture = load(bg_path)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bg)

	var l = _label(text, font_px, Color.WHITE)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.add_theme_color_override("font_outline_color", Color("2E5A1C"))
	l.add_theme_constant_override("outline_size", maxi(2, int(round(6.0 * u))))
	b.add_child(l)

	b.pressed.connect(on_press)
	return b

func _social_button(text: String, icon_path: String, bg_path: String, bg_color: Color,
		fg: Color, pos: Vector2, sz: Vector2, on_press: Callable) -> Button:
	var b = Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = sz
	var empty = StyleBoxEmpty.new()
	_set_button_styles(b, empty)
	account_box.add_child(b)
	UiKit.add_press_bounce(b, 0.96)

	if bg_path != "" and ResourceLoader.exists(bg_path):
		var bg = TextureRect.new()
		bg.texture = load(bg_path)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bg)
	else:
		var p = Panel.new()
		p.add_theme_stylebox_override("panel", _round_box(bg_color, Color(0, 0, 0, 0.25), 3.0, sz.y / u / 2.0))
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(p)

	var fsize = maxi(8, int(round(30.0 * u)))
	var text_w = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var icon_sz = sz.y * 0.50
	var gap = 14.0 * u
	var has_icon = ResourceLoader.exists(icon_path)
	var group_w = text_w + (icon_sz + gap if has_icon else 0.0)
	var x = (sz.x - group_w) / 2.0

	if has_icon:
		var ic = TextureRect.new()
		ic.texture = load(icon_path)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.position = Vector2(x, (sz.y - icon_sz) / 2.0)
		ic.size = Vector2(icon_sz, icon_sz)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		x += icon_sz + gap

	var l = _label(text, 30.0, fg, HORIZONTAL_ALIGNMENT_LEFT)
	l.position = Vector2(x, 0)
	l.size = Vector2(text_w + 8.0 * u, sz.y)
	b.add_child(l)

	b.pressed.connect(on_press)
	return b

func _acc_label(text: String, y: float, h: float, font_px: float, color: Color) -> Label:
	var l = _label(text, font_px, color)
	l.position = Vector2(0, y)
	l.size = Vector2(usable_w, h * u)
	l.clip_text = true
	account_box.add_child(l)
	return l


func _acc_button(text: String, pos: Vector2, sz: Vector2, bg: Color, border: Color, fg: Color,
		font_px: float, on_press: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	_set_button_styles(b, _round_box(bg, border, 3.0, sz.y / u / 2.0))
	for col in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(col, fg)
	b.add_theme_constant_override("outline_size", maxi(1, int(round(1.5 * u))))   # thin outline = bolder text
	b.add_theme_color_override("font_outline_color", fg)
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", maxi(8, int(round(font_px * u))))
	account_box.add_child(b)
	UiKit.add_press_bounce(b)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b

func _set_status(msg: String, is_error := false):
	_status_text = msg
	_status_error = is_error
	if status_lbl == null or not is_instance_valid(status_lbl):
		return
	status_lbl.text = msg
	status_lbl.add_theme_color_override("font_color", ERROR_COL if is_error else OK_COL)

func _on_google_pressed():
	if _busy:
		return
	_busy = true
	Analytics.track("login_click", {"provider": "google"})
	_set_status("Signing in...")
	CloudSync.start_google_login()

func _on_apple_pressed():
	if _busy:
		return
	_busy = true
	Analytics.track("login_click", {"provider": "apple"})
	_set_status("Signing in...")
	CloudSync.start_apple_login()

func _on_cloud_login_finished(success: bool, message: String):
	_busy = false
	if success:
		Analytics.track("login_success", {"provider": CloudSync.provider_label()})
		_set_status(message, message != "")
	else:
		Analytics.track("login_fail", {"message": message})
		_set_status(message, true)
	_build_ui()

func _on_sync_pressed():
	if _busy:
		return
	_busy = true
	Analytics.track("sync_click")
	_set_status("Syncing...")
	CloudSync.sync_now(false, func(ok):
		Analytics.track("sync_result", {"success": ok})
		_busy = false
		_set_status("Progress saved to your account." if ok else "Sync failed. Check your internet and try again.", not ok)
	)

func _on_logout_pressed():
	if _busy:
		return
	Analytics.track("logout_click")
	CloudSync.logout()
	_set_status("Logged out. Your progress stays on this device.")
	_build_ui()

func _on_delete_pressed(btn: Button):
	if _busy:
		return
	if not _confirm_delete:
		_confirm_delete = true
		Analytics.track("delete_account_tap")
		btn.text = "Tap again"
		_set_status("This deletes your account and cloud data.", true)
		return
	_busy = true
	Analytics.track("delete_account_confirm")
	_set_status("Deleting account...")
	CloudSync.delete_account(func(ok, msg):
		Analytics.track("delete_account_result", {"success": ok})
		_busy = false
		if ok:
			_set_status("Account deleted. Your progress stays on this device.")
		else:
			_set_status("Could not delete: %s" % msg, true)
		_build_ui()
	)
