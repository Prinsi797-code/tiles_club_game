extends Control
# Shop screen: coins / hint / undo / shuffle bundles, coin-only packs,
# Remove Ads, and a Restore Purchases button - all backed by real Apple
# In-App Purchases through the IAPManager autoload (scripts/IAPManager.gd).
# Coin / power-up amounts come from Firebase Remote Config (RemoteConfig autoload).
#
# Reached from MainMenu's top-right cart button.
#
# ANALYTICS (via the Analytics autoload):
#   screen_view (shop), shop_back, purchase_click, purchase_started,
#   purchase_success, purchase_fail, purchase_cancel, purchase_popup_ok,
#   restore_click, restore_finished
#   Every purchase_* event carries: product_id, product_type, price
#
# LAYOUT: every size below is written in "design units" (u) for a card
# that is DESIGN_CARD_W wide, then multiplied by `u = card_w / DESIGN_CARD_W`.
# The card width is min(screen width - margins, MAX_CARD_W), so the SAME
# layout scales cleanly from a small iPhone up to an iPad.

const BG_IMG := "res://images/backgrounds/splash.png"
const BACK_IMG := "res://images/backgrounds/backbutton.png"
const COIN_PILL_IMG := "res://images/backgrounds/Rectangle.png"
const COIN_ICON_IMG := "res://images/backgrounds/coin.png"

const BUNDLE_BG := "res://images/shop/backgroundshare.png"   # bundle cards
const ADS_BG := "res://images/shop/adsbg.png"                # Remove Ads bar
const ROW_BG := "res://images/shop/bg.png"                   # coin-only rows
const BUY_BTN := "res://images/shop/btn.png"                 # green price button
const ADS_ICON := "res://images/shop/ads.png"
const COIN_ICON := "res://images/shop/coin.png"
const UNDO_ICON := "res://images/shop/back.png"
const HINT_ICON := "res://images/shop/magic.png"
const SHUFFLE_ICON := "res://images/shop/suffle.png"
const BUNDLE_IMGS := {
	"super_bundle_pack": "res://images/shop/superbundle.png",
	"mega_bundle_pack": "res://images/shop/megabundle.png",
	"brilliance_bundle_pack": "res://images/shop/brilliancebundle.png",
	"ultimate_bundle_pack": "res://images/shop/ultimatebundle.png",
}
var _leaving := false
var ad_reserve := 0.0   # banner ke liye neeche chhodi gayi jagah

const SP_HEADER := "res://images/purchase/header.png"
const SP_COIN := "res://images/purchase/coin.png"
const SP_UNDO := "res://images/purchase/back.png"
const SP_HINT := "res://images/purchase/magic.png"
const SP_SHUFFLE := "res://images/purchase/shuffle.png"

const SP_OK_BTN := "res://images/backgrounds/level.png"   # OK button image (agar alag wide button image ho to path badlo)
const SP_BORDER := Color("#42210B")      # text border
const SP_GRAD_TOP := Color("#FFF70C")    # text gradient (upar)
const SP_GRAD_BOT := Color("#FF9500")    # text gradient (neeche)
const SP_PANEL_BG := Color(1.0, 0.95, 0.84)
const SP_PANEL_BORDER := Color(0.93, 0.55, 0.38)
const SP_POPUP_MAX_W := 640.0
const SP_POPUP_W_FRAC := 0.80      # pehle 0.89 -> popup chhota
const SP_HEADER_UP_FRAC := 0.80    # pehle 0.68 -> header aur upar
const SP_COIN_FRAC := 0.40         # same
const SP_TOP_GAP := 0.0            # header ke neeche se coin row tak ka gap (pw ka hissa)
const SP_COIN_ROT_DEG := -8.0     # coin ka tilt (degree). + = clockwise, - = anti-clockwise
const SP_TEXT_GAP := -0.01        # +1200 aur Coins ke beech gap (pw ka hissa). Aur kam karna ho to -0.02
const SP_GRADIENT_SHADER := """
shader_type canvas_item;
uniform vec4 top_color : source_color = vec4(1.0, 0.969, 0.047, 1.0);
uniform vec4 bottom_color : source_color = vec4(1.0, 0.584, 0.0, 1.0);
uniform float y_start = 0.0;
uniform float y_end = 50.0;
varying float ly;
void vertex() {
	ly = VERTEX.y;
}
void fragment() {
	float t = clamp((ly - y_start) / max(y_end - y_start, 0.001), 0.0, 1.0);
	COLOR = vec4(mix(top_color.rgb, bottom_color.rgb, t), COLOR.a);
}
"""
var _sp_shader: Shader

# The real cream card inside backgroundshare.png (the PNG is mostly empty
# padding around it). Cropping to exactly this rect makes the card fill
# the whole bundle tab, and its aspect (1547:451 = 3.43) sets the height.
const BUNDLE_BG_REGION := Rect2(63, 233, 1547, 451)

# Every text on this page uses Baloo Bhai 2 SemiBold (the project-wide
# default theme font is the thinner Regular weight).
const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-SemiBold.ttf"
const FONT_REGULAR_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Regular.ttf"   # only the small "No Ads & +300 Coins" line
# Medium weight for the coin amount ("x1200") and the undo/hint/shuffle chips
# ("x3") under each bundle title. The titles stay SemiBold.
const FONT_MEDIUM_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Medium.ttf"
# Bold weight, used only for the green price buttons.
const FONT_BOLD_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf"
const MEDIUM_THICKEN_U := 0.0   # extra stroke on Medium text (0 = pure Medium; try 0.4 for a touch bolder)
var _font: Font
var _font_regular: Font
var _font_medium: Font
var _font_bold: Font
# Thickens SemiBold a little so it matches the Figma weight: the text is
# also outlined in its OWN colour, this many design-units thick (0 = off).
const TEXT_THICKEN_U := 0.9

const MAX_CARD_W := 700.0     # widest a card gets (iPad); phones use screen width - margins
const SIDE_MARGIN := 22.0
const DESIGN_CARD_W := 344.0   # card width in the Figma file; every size below is in this unit
const BUY_W := 62.0   # price button size (design units)
const BUY_H := 33.0
const TEXT_DARK := Color(0.36, 0.17, 0.05)   # brown text on cream cards

var coin_pill_lbl: Label
var _net: NoInternetWatcher

var buy_buttons: Dictionary = {}   # product_id -> Button
var buy_button_base_text: Dictionary = {}  # product_id -> its normal (non-pending) label

var toast_label: Label
var toast_tween: Tween

# Coin amount ("x1200") font size in design units: a bit smaller on iPhone
# (narrow canvas) than on iPad. PHONE_MAX_W = widest canvas still treated as a phone.
const AMOUNT_FONT_PHONE := 21.0
const AMOUNT_FONT_TABLET := 23.0
const PHONE_MAX_W := 800.0
var is_phone: bool = true

var u: float = 1.0   # design-unit -> pixel scale (set in _build_ui)

# ---- purchase popup / analytics state ----
var _popup: Control = null
var _started_here: Dictionary = {}   # purchases started from THIS screen (popup + events)
var _shown_coins: int = 0            # coins currently displayed in the pill

# Remote Config snapshot the screen was built with (to detect later changes).
var _built_sig: String = ""


func _ready():
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH)
	if ResourceLoader.exists(FONT_REGULAR_PATH):
		_font_regular = load(FONT_REGULAR_PATH)
	if ResourceLoader.exists(FONT_MEDIUM_PATH):
		_font_medium = load(FONT_MEDIUM_PATH)
	if ResourceLoader.exists(FONT_BOLD_PATH):
		_font_bold = load(FONT_BOLD_PATH)
	IAPManager.products_loaded.connect(_on_products_loaded)
	IAPManager.purchase_started.connect(_on_purchase_started)
	IAPManager.purchase_succeeded.connect(_on_purchase_succeeded)
	IAPManager.purchase_failed.connect(_on_purchase_failed)
	IAPManager.restore_finished.connect(_on_restore_finished)
	RemoteConfig.config_ready.connect(_on_remote_config_ready)

	_build_ui()
	_built_sig = IAPManager.shop_signature()
	_fade_in()
	_refresh_currency_pills()
	Analytics.screen("shop")
	_net = NoInternetWatcher.attach(self)
	#AdManager.preload_interstitial()
	if RemoteConfig.get_flag("common_show_banner"):
		AdManager.show_banner("common")


func _notification(what):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _popup != null and is_instance_valid(_popup):
			return   # success popup khula ho to back ignore
		_go_back()

func _exit_tree() -> void:
	AdManager.hide_banner("common")

func _go_back() -> void:
	if _leaving:
		return
	_leaving = true
	Analytics.track("shop_back")
	AdManager.hide_banner("common")

	# Jahan se aaye the wahin wapas: GameScreen se aaye to GameScreen, warna MainMenu.
	var target := "res://scenes/MainMenu.tscn"
	if GameData.shop_return_scene != "":
		target = GameData.shop_return_scene
		if GameData.shop_return_daily_date != "":
			# Daily Challenge se aaye the to wahi challenge dobara khule
			GameData.is_daily_challenge = true
			GameData.daily_challenge_date = GameData.shop_return_daily_date
	GameData.shop_return_scene = ""
	GameData.shop_return_daily_date = ""

	GameData.goto_scene(target)
	
func _fade_in():
	modulate.a = 0.0
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.25)


# Short coin text so big counts never overflow the pill (same rule as
# GameScreen): 0-9999 -> "9999", 31507 -> "31.5K", 1250000 -> "1.2M".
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

const HDR_PILL_W := 150.0   # coin + wisdom pill ki width. Aur chhoti: 140, badi: 165
const TERMS_URL := "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
const PRIVACY_URL := "https://tileclubgames.blogspot.com/2026/10/privacy-policy.html"
func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Same fallback GameScreen uses: a 0x0 size read here would collapse
	# the whole page, so use the viewport rect if layout hasn't run yet.
	var vp = get_viewport_rect().size
	var vw = size.x if size.x > 1.0 else vp.x
	var vh = size.y if size.y > 1.0 else vp.y

	# splash.png behind everything (no dim - it's the same art as the menu).
	SkyScene.build(self, "splash", false)

	is_phone = vw <= PHONE_MAX_W
	var card_w = minf(vw - 2.0 * SIDE_MARGIN, MAX_CARD_W)
	u = card_w / DESIGN_CARD_W

	# ---------- Header: back button (left) + coin pill (right) ----------
	var hdr_btn_sz = 96.0
	var back_btn = UiKit.make_image_button(Vector2(20, UiKit.HEADER_TOP), hdr_btn_sz, BACK_IMG, "<")
	back_btn.pressed.connect(_go_back)
	add_child(back_btn)
	_build_coin_pill(vw, hdr_btn_sz)

	# ---------- Scrollable body ----------
	ad_reserve = 70.0 if RemoteConfig.get_flag("common_show_banner") else 0.0
	var list_top = UiKit.HEADER_TOP + hdr_btn_sz + 18.0
	var scroll = UiKit.make_centered_scroll(Vector2(0, list_top), Vector2(vw, vh - list_top - ad_reserve))
	add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)
	var list = VBoxContainer.new()
	list.custom_minimum_size = Vector2(card_w, 0)
	list.add_theme_constant_override("separation", int(round(11.0 * u)))
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	center.add_child(list)

	# Bundles (coins + all 3 power-ups) - amounts come from Remote Config
	list.add_child(_build_bundle_card("super_bundle_pack", "Super Bundle", card_w))
	list.add_child(_build_bundle_card("mega_bundle_pack", "Mega Bundle", card_w))
	list.add_child(_build_bundle_card("brilliance_bundle_pack", "Brilliance Bundle", card_w))
	list.add_child(_build_bundle_card("ultimate_bundle_pack", "Ultimate Bundle", card_w))

	# Remove Ads
	list.add_child(_build_remove_ads_row(card_w))

	# Coin-only packs - amounts come from Remote Config
	for pid in IAPManager.COIN_PACKS.keys():
		list.add_child(_build_coin_row(pid, IAPManager.get_coin_amount(pid), card_w))

	# Restore Purchases  •  Terms of Use  •  Privacy Policy (ek hi line me, teeno clickable)
	var links = RichTextLabel.new()
	links.bbcode_enabled = true
	links.fit_content = true
	links.scroll_active = false
	links.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	links.custom_minimum_size = Vector2(0, 56.0 * u)
	links.mouse_filter = Control.MOUSE_FILTER_PASS   # scroll bhi chalta rahe
	if _font != null:
		links.add_theme_font_override("normal_font", _font)
	links.add_theme_font_size_override("normal_font_size", int(round(13.0 * u)))
	links.add_theme_color_override("default_color", Color(1, 1, 1))
	links.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	links.add_theme_constant_override("outline_size", 4)
	links.text = "[center][url=restore][u]Restore Purchases[/u][/url]   •   [url=terms][u]Terms of Use[/u][/url]   •   [url=privacy][u]Privacy Policy[/u][/url][/center]"
	links.meta_clicked.connect(_on_footer_link)
	list.add_child(links)

	# Breathing room under the last item (home indicator / ad strip).
	var bottom_space = Control.new()
	bottom_space.custom_minimum_size = Vector2(0, UiKit.safe_bottom(self) + 24.0)
	bottom_space.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(bottom_space)

	# ---------- Toast ----------
	toast_label = Label.new()
	toast_label.text = ""
	_apply_font(toast_label)
	toast_label.position = Vector2(0, vh - 110 - ad_reserve)
	toast_label.size = Vector2(vw, 40)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 22)
	toast_label.add_theme_color_override("font_color", Color(1, 1, 1))
	toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	toast_label.add_theme_constant_override("outline_size", 4)
	toast_label.modulate.a = 0.0
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_label)

# Same coin counter as the gameplay header: dark pill + coin overlapping
# its left edge + count centred in the free area to the right.
func _build_coin_pill(vw: float, hdr_btn_sz: float) -> void:
	var pill_h = 76.0
	var pill_w = HDR_PILL_W
	var coin_sz = 80.0
	var coin_overlap = 22.0
	var panel = Control.new()
	panel.position = Vector2(vw - 20 - pill_w, UiKit.HEADER_TOP + (hdr_btn_sz - pill_h) / 2.0)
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

	coin_pill_lbl = Label.new()
	coin_pill_lbl.text = _format_coins(GameData.coins)
	_apply_font(coin_pill_lbl)
	var coin_right = coin_sz * (447.0 / 512.0) - coin_overlap   # coin.png has transparent padding
	coin_pill_lbl.position = Vector2(coin_right, 0)
	coin_pill_lbl.size = Vector2(pill_w - coin_right, pill_h)
	coin_pill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coin_pill_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coin_pill_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	coin_pill_lbl.add_theme_font_size_override("font_size", 30)
	coin_pill_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	coin_pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(coin_pill_lbl)

	var icon = TextureRect.new()
	icon.texture = load(COIN_ICON_IMG)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(coin_sz, coin_sz)
	icon.position = Vector2(-coin_overlap, (pill_h - coin_sz) / 2.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)

	_shown_coins = GameData.coins


# ---------------------------------------------------------------
# Card builders
# ---------------------------------------------------------------

# Empty card of a fixed size with `bg_path` stretched behind it.
# PASS (not STOP) on everything so a touch-drag that starts anywhere on
# a card still reaches the ScrollContainer above.
func _make_card(bg_path: String, w: float, h: float, region: Rect2 = Rect2()) -> Control:
	var card = Control.new()
	card.custom_minimum_size = Vector2(w, h)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	if ResourceLoader.exists(bg_path):
		var tex: Texture2D = load(bg_path)
		if region.size.x > 0.0:
			var atlas = AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = region
			tex = atlas
		var bg = TextureRect.new()
		bg.texture = tex
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_child(bg)
	return card


# Applies the page font (SemiBold) to a Label or Button.
func _apply_font(c: Control) -> void:
	if _font != null:
		c.add_theme_font_override("font", _font)


# Places `node` at (x, y) with size (w, h), all in design units.
func _put(parent: Control, node: Control, x: float, y: float, w: float, h: float) -> void:
	node.position = Vector2(x, y) * u
	node.size = Vector2(w, h) * u
	parent.add_child(node)


func _make_icon(path: String, keep_aspect: bool = true) -> TextureRect:
	var icon = TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if keep_aspect else TextureRect.STRETCH_SCALE
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	if ResourceLoader.exists(path):
		icon.texture = load(path)
	return icon


func _make_label(text: String, font_u: float, color: Color, regular: bool = false, medium: bool = false) -> Label:
	var lbl = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", int(round(font_u * u)))
	lbl.add_theme_color_override("font_color", color)
	if regular and _font_regular != null:
		lbl.add_theme_font_override("font", _font_regular)
		lbl.add_theme_constant_override("outline_size", 0)
	elif medium and _font_medium != null:
		lbl.add_theme_font_override("font", _font_medium)
		lbl.add_theme_constant_override("outline_size", int(round(MEDIUM_THICKEN_U * u)))
		lbl.add_theme_color_override("font_outline_color", color)
	else:
		_apply_font(lbl)
		# The global theme draws a thick DARK outline on every Label, which
		# smears text on the cream cards. Replace it with a thin outline in
		# the text's own colour: no smear, just a bolder stroke.
		lbl.add_theme_constant_override("outline_size", int(round(TEXT_THICKEN_U * u)))
		lbl.add_theme_color_override("font_outline_color", color)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	return lbl


func _build_bundle_card(product_id: String, title_text: String, card_w: float) -> Control:
	var b: Dictionary = IAPManager.get_bundle(product_id)   # from Remote Config
	var card = _make_card(BUNDLE_BG, card_w, (DESIGN_CARD_W * BUNDLE_BG_REGION.size.y / BUNDLE_BG_REGION.size.x) * u, BUNDLE_BG_REGION)

	# Chest art on the left.
	var art = _make_icon(BUNDLE_IMGS.get(product_id, ""))
	_put(card, art, 4, 8, 88, 84)

	# Title.
	var title = _make_label(title_text, 20.0, TEXT_DARK)
	_put(card, title, 97.6, 8, 172, 26)

	# Coins amount.
	var coin_ic = _make_icon(COIN_ICON)
	_put(card, coin_ic, 97.6, 35, 20, 20)
	var coin_lbl = _make_label("x%d" % int(b.get("coins", 0)), AMOUNT_FONT_PHONE if is_phone else AMOUNT_FONT_TABLET, TEXT_DARK, false, true)   # Medium
	_put(card, coin_lbl, 122, 32, 140, 26)

	# Power-up chips: undo / hint / shuffle.
	var chip_w = 52.0
	var chip_gap = 7.0
	var chips = [
		[UNDO_ICON, int(b.get("undo", 0))],
		[HINT_ICON, int(b.get("hint", 0))],
		[SHUFFLE_ICON, int(b.get("shuffle", 0))],
	]
	for i in range(chips.size()):
		var chip = _make_chip(chips[i][0], "x%d" % chips[i][1], chip_w)
		_put(card, chip, 97.6 + i * (chip_w + chip_gap), 63, chip_w, 27)

	# Price button, right side.
	# (Bundles consumable hain, baar-baar kharide ja sakte hain: "Owned" nahi lagta.)
	var buy_btn = _make_buy_button(product_id)
	_put(card, buy_btn, DESIGN_CARD_W - 10 - BUY_W, (71.0 - BUY_H) / 2.0, BUY_W, BUY_H)
	return card

func _make_chip(icon_path: String, text: String, chip_w: float) -> Control:
	var chip = PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.93, 0.80, 0.55)
	sb.border_color = Color(0.93, 0.55, 0.38, 1.0)
	sb.set_border_width_all(max(1, int(round(1.2 * u))))
	sb.set_corner_radius_all(int(round(9.0 * u)))
	sb.content_margin_left = 3.0 * u
	sb.content_margin_right = 3.0 * u
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	chip.add_theme_stylebox_override("panel", sb)

	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(round(2.0 * u)))
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	chip.add_child(row)
	var icon = _make_icon(icon_path)
	icon.custom_minimum_size = Vector2(16.0, 16.0) * u
	row.add_child(icon)
	var lbl = _make_label(text, 18.0, TEXT_DARK, false, true)   # Medium
	row.add_child(lbl)
	return chip


func _build_remove_ads_row(card_w: float) -> Control:
	var product_id = IAPManager.REMOVE_ADS_ID
	var card = _make_card(ADS_BG, card_w, (DESIGN_CARD_W * 512.0 / 2477.0) * u)

	var icon = _make_icon(ADS_ICON)
	_put(card, icon, 8, 9, 53, 53)

	var title = _make_label("Remove Ads", 20.0, Color(1, 1, 1))
	_put(card, title, 66, 10, 190, 28)
	var sub = _make_label("No Ads & +%d Coins" % IAPManager.get_remove_ads_bonus(), 16.5, Color(1, 1, 1), true)
	_put(card, sub, 66, 38, 200, 24)

	var buy_btn = _make_buy_button(product_id)
	_put(card, buy_btn, DESIGN_CARD_W - 10 - BUY_W, (71.0 - BUY_H) / 2.0, BUY_W, BUY_H)

	# Remove Ads non-consumable hai: kharidne ke baad "Owned"
	if GameData.ads_removed:
		_mark_owned(product_id)
	return card

func _mark_owned(pid: String) -> void:
	if not buy_buttons.has(pid):
		return
	var b: Button = buy_buttons[pid]
	if not is_instance_valid(b):
		return
	b.disabled = true
	b.text = "Owned"
	_fit_buy_text(b, "Owned")
	buy_button_base_text[pid] = "Owned"
	
func _build_coin_row(product_id: String, amount: int, card_w: float) -> Control:
	var row_h = DESIGN_CARD_W * 512.0 / 3274.0 * 1.0
	var card = _make_card(ROW_BG, card_w, row_h * 1.0 * u)

	var icon = _make_icon(COIN_ICON)
	_put(card, icon, 10, (row_h - 38.0) / 2.0, 38, 38)

	var lbl = _make_label("X%d" % amount, 24.0, TEXT_DARK)
	_put(card, lbl, 58, (row_h - 32.0) / 2.0, 190, 32)

	var buy_btn = _make_buy_button(product_id)
	_put(card, buy_btn, DESIGN_CARD_W - 10 - BUY_W, (row_h - BUY_H) / 2.0, BUY_W, BUY_H)
	return card


# Price button drawn with images/shop/btn.png (a StyleBoxTexture, so the
# text stays a normal Button text and the IAP handlers below can keep
# changing btn.text exactly like before).
func _make_buy_button(product_id: String) -> Button:
	var btn = Button.new()
	var label_text = IAPManager.get_price_text(product_id)
	btn.text = label_text
	_apply_font(btn)
	# Price text uses the Bold weight.
	if _font_bold != null:
		btn.add_theme_font_override("font", _font_bold)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.clip_text = true
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.7))
	btn.add_theme_color_override("font_outline_color", Color(0.12, 0.3, 0.05, 0.95))
	btn.add_theme_constant_override("outline_size", int(round(2.5 * u)))
	if ResourceLoader.exists(BUY_BTN):
		var st = StyleBoxTexture.new()
		st.texture = load(BUY_BTN)
		var st_dis = st.duplicate()
		st_dis.modulate_color = Color(0.6, 0.6, 0.6, 0.85)
		for state in ["normal", "hover", "pressed", "focus"]:
			btn.add_theme_stylebox_override(state, st)
		btn.add_theme_stylebox_override("disabled", st_dis)
	else:
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0.45, 0.75, 0.2)
		sb.set_corner_radius_all(int(round(14.0 * u)))
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			btn.add_theme_stylebox_override(state, sb)
	_fit_buy_text(btn, label_text)
	UiKit.add_press_bounce(btn)
	btn.pressed.connect(func(): _on_buy_pressed(product_id))
	buy_buttons[product_id] = btn
	buy_button_base_text[product_id] = label_text
	return btn


# Real StoreKit prices can be long ("₹ 1,499.00", "CHF 12.90"), so the
# font shrinks with the text instead of overflowing the button.
# (Sizes are bigger than before; if text gets cut, lower the 17.0 to 16.0.)
func _fit_buy_text(btn: Button, text: String) -> void:
	var n = text.length()
	var f = 17.0
	if n > 9:
		f = 10.5
	elif n > 7:
		f = 12.5
	elif n > 5:
		f = 14.5
	btn.add_theme_font_size_override("font_size", int(round(f * u)))


# ---------------------------------------------------------------
# Analytics helpers
# ---------------------------------------------------------------

func _product_type(pid: String) -> String:
	if IAPManager.COIN_PACKS.has(pid):
		return "coin_pack"
	if IAPManager.BUNDLES.has(pid):
		return "bundle"
	return "remove_ads"


func _purchase_params(pid: String) -> Dictionary:
	return {
		"product_id": pid,
		"product_type": _product_type(pid),
		"price": IAPManager.get_price_text(pid),
	}


# ---------------------------------------------------------------
# Data refresh
# ---------------------------------------------------------------

func _refresh_currency_pills():
	_shown_coins = GameData.coins
	if coin_pill_lbl:
		coin_pill_lbl.text = _format_coins(GameData.coins)


# After the success popup's OK: the pill counts up to the new coin total.
func _animate_coins() -> void:
	if coin_pill_lbl == null:
		return
	var from_v := _shown_coins
	var to_v: int = GameData.coins
	_shown_coins = to_v
	if from_v == to_v:
		coin_pill_lbl.text = _format_coins(to_v)
		return
	var t = create_tween()
	t.tween_method(func(v: float): coin_pill_lbl.text = _format_coins(int(v)),
		float(from_v), float(to_v), 0.7).set_ease(Tween.EASE_OUT)


func _toast(msg: String):
	if toast_tween:
		toast_tween.kill()
	toast_label.text = msg
	toast_label.modulate.a = 1.0
	toast_tween = create_tween()
	toast_tween.tween_interval(1.4)
	toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.4)


# Remote Config fetch shop khulne ke baad finish ho aur values badli hon,
# tabhi screen rebuild hoti hai (popup ya purchase chal raha ho to nahi).
func _on_remote_config_ready():
	if _popup != null or not _started_here.is_empty():
		return
	if IAPManager.shop_signature() != _built_sig:
		get_tree().reload_current_scene()

# ---------------------------------------------------------------
# Purchase success popup
# ---------------------------------------------------------------

func _reward_text(pid: String) -> String:
	var lines: Array = []
	if IAPManager.COIN_PACKS.has(pid):
		lines.append("+%d Coins" % IAPManager.get_coin_amount(pid))
	elif IAPManager.BUNDLES.has(pid):
		var b: Dictionary = IAPManager.get_bundle(pid)
		lines.append("+%d Coins" % int(b.get("coins", 0)))
		lines.append("+%d Undo   +%d Hint   +%d Shuffle" % [int(b.get("undo", 0)), int(b.get("hint", 0)), int(b.get("shuffle", 0))])
	elif pid == IAPManager.REMOVE_ADS_ID:
		lines.append("Ads Removed")
		lines.append("+%d Coins" % IAPManager.get_remove_ads_bonus())
	elif pid == IAPManager.REMOVE_ADS_SALE_ID:
		lines.append("Ads Removed")
		lines.append("+%d Coins" % IAPManager.REMOVE_ADS_SALE_COINS)
	return "\n".join(lines)

# Popup me kya dikhana hai (coins, powerups, ads removed).
func _reward_data(pid: String) -> Dictionary:
	var d := {"coins": 0, "undo": 0, "hint": 0, "shuffle": 0, "ads_removed": false}
	if IAPManager.COIN_PACKS.has(pid):
		d["coins"] = IAPManager.get_coin_amount(pid)
	elif IAPManager.BUNDLES.has(pid):
		var b: Dictionary = IAPManager.get_bundle(pid)
		d["coins"] = int(b.get("coins", 0))
		d["undo"] = int(b.get("undo", 0))
		d["hint"] = int(b.get("hint", 0))
		d["shuffle"] = int(b.get("shuffle", 0))
	elif pid == IAPManager.REMOVE_ADS_ID:
		d["ads_removed"] = true
		d["coins"] = IAPManager.get_remove_ads_bonus()
	elif pid == IAPManager.REMOVE_ADS_SALE_ID:
		d["ads_removed"] = true
		d["coins"] = IAPManager.REMOVE_ADS_SALE_COINS
	return d


func _sp_label(text: String, fs: int, sz: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.size = sz
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font_bold != null:
		l.add_theme_font_override("font", _font_bold)
	l.add_theme_font_size_override("font_size", fs)
	return l


# Border (#42210B) wala text. gradient = true -> fill #FFF70C -> #FF9500,
# false -> fill white. Border alag layer me neeche hai, isliye gradient
# border ko rang nahi karta.
func _make_fancy_text(text: String, fs: int, sz: Vector2, gradient: bool = true) -> Control:
	var root := Control.new()
	root.custom_minimum_size = sz
	root.size = sz
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Layer 1: border
	var border := _sp_label(text, fs, sz)
	border.add_theme_color_override("font_color", SP_BORDER)
	border.add_theme_color_override("font_outline_color", SP_BORDER)
	border.add_theme_constant_override("outline_size", maxi(4, int(fs * 0.18)))
	root.add_child(border)

	# Layer 2: fill
	var fill := _sp_label(text, fs, sz)
	fill.add_theme_color_override("font_color", Color(1, 1, 1))
	fill.add_theme_constant_override("outline_size", 0)
	if gradient:
		if _sp_shader == null:
			_sp_shader = Shader.new()
			_sp_shader.code = SP_GRADIENT_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = _sp_shader
		mat.set_shader_parameter("top_color", SP_GRAD_TOP)
		mat.set_shader_parameter("bottom_color", SP_GRAD_BOT)
		mat.set_shader_parameter("y_start", sz.y * 0.5 - fs * 0.45)
		mat.set_shader_parameter("y_end", sz.y * 0.5 + fs * 0.45)
		fill.material = mat
	root.add_child(fill)
	return root


func _make_reward_chip(icon_path: String, text: String, w: float, h: float) -> Control:
	var chip := Panel.new()
	chip.size = Vector2(w, h)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.93, 0.80, 0.55)
	sb.border_color = SP_PANEL_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(h * 0.22))
	chip.add_theme_stylebox_override("panel", sb)

	if ResourceLoader.exists(icon_path):
		var isz := h * 0.46
		var ic := TextureRect.new()
		ic.texture = load(icon_path)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.size = Vector2(isz, isz)
		ic.position = Vector2((w - isz) / 2.0, h * 0.08)
		chip.add_child(ic)

	var lbl := _sp_label(text, int(h * 0.17), Vector2(w, h * 0.34))
	lbl.position = Vector2(0, h * 0.58)
	lbl.add_theme_color_override("font_color", TEXT_DARK)
	lbl.add_theme_color_override("font_outline_color", TEXT_DARK)
	lbl.add_theme_constant_override("outline_size", 0)
	chip.add_child(lbl)
	return chip


func _show_success_popup(product_id: String) -> void:
	if _popup != null and is_instance_valid(_popup):
		_popup.queue_free()

	var vp = get_viewport_rect().size
	var vw = size.x if size.x > 1.0 else vp.x
	var vh = size.y if size.y > 1.0 else vp.y
	var data := _reward_data(product_id)

	_popup = Control.new()
	_popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_popup)

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.add_child(dim)

	# ---------- sizes (sab kuch popup width `pw` se) ----------
	var pw := minf(vw * SP_POPUP_W_FRAC, SP_POPUP_MAX_W)
	var pad := pw * 0.06

	var header_tex: Texture2D = null
	if ResourceLoader.exists(SP_HEADER):
		header_tex = load(SP_HEADER)
	var header_w := pw * 0.96
	var header_h := header_w * 0.30
	if header_tex != null and header_tex.get_width() > 0:
		header_h = header_w * float(header_tex.get_height()) / float(header_tex.get_width())
	var header_up := header_h * SP_HEADER_UP_FRAC   # header ka hissa panel ke UPAR

	# ---------- OK button size (image ka aspect ratio bacha ke) ----------
	var ok_tex: Texture2D = null
	if ResourceLoader.exists(SP_OK_BTN):
		ok_tex = load(SP_OK_BTN)
	var ok_aspect := 5.6   # fallback (w / h)
	if ok_tex != null and ok_tex.get_height() > 0:
		ok_aspect = float(ok_tex.get_width()) / float(ok_tex.get_height())
	var ok_w := pw * 0.84
	var ok_h := ok_w / ok_aspect
	if ok_h > pw * 0.17:
		ok_h = pw * 0.17
		ok_w = ok_h * ok_aspect

	# ---------- vertical layout ----------
		# ---------- vertical layout ----------
	var y := (header_h - header_up) + pw * SP_TOP_GAP
	var coin_sz := pw * SP_COIN_FRAC
	var row_h := coin_sz * 0.90
	var coin_row_y := y
	y += row_h + pw * 0.02

	var has_powerups: bool = data["undo"] > 0 or data["hint"] > 0 or data["shuffle"] > 0
	var chip_h := pw * 0.25
	var chips_y := y
	if has_powerups:
		y += chip_h + pw * 0.03

	var ads_y := y
	if data["ads_removed"]:
		y += pw * 0.10

	var ok_y := y + pw * 0.01
	var panel_h := ok_y + ok_h + pw * 0.05

	# ---------- panel (koi border nahi) ----------
	var panel := Panel.new()
	panel.size = Vector2(pw, panel_h)
	panel.position = Vector2((vw - pw) / 2.0, (vh - panel_h) / 2.0 + header_up * 0.5)
	panel.pivot_offset = panel.size / 2.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = SP_PANEL_BG
	sb.set_border_width_all(0)
	sb.set_corner_radius_all(int(pw * 0.08))
	panel.add_theme_stylebox_override("panel", sb)
	_popup.add_child(panel)

	# ---------- coin art + "+6800" / "Coins" ----------
		# ---------- coin art + "+amount" / "Coins" ----------
	if ResourceLoader.exists(SP_COIN):
		var coin := TextureRect.new()
		coin.texture = load(SP_COIN)
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.size = Vector2(coin_sz, coin_sz)
		coin.position = Vector2(pw * 0.02, coin_row_y + (row_h - coin_sz) / 2.0)
		coin.pivot_offset = coin.size / 2.0
		coin.rotation_degrees = SP_COIN_ROT_DEG
		panel.add_child(coin)

	var tx := pw * 0.02 + coin_sz + pw * 0.01
	var tw := pw - tx - pad

	# Dono text ek group me, row ke beech me (gap SP_TEXT_GAP se control hota hai)
	var amt_fs := int(pw * 0.125)
	var cn_fs := int(pw * 0.085)
	var amt_h := amt_fs * 1.3
	var cn_h := cn_fs * 1.3
	var block_h := amt_h + cn_h + pw * SP_TEXT_GAP
	var block_y := coin_row_y + (row_h - block_h) / 2.0

	var amt := _make_fancy_text("+%d" % int(data["coins"]), amt_fs, Vector2(tw, amt_h), true)
	amt.position = Vector2(tx, block_y)
	panel.add_child(amt)

	# "Coins": #42210B fill, bina border
	var coins_txt := _sp_label("Coins", cn_fs, Vector2(tw, cn_h))
	coins_txt.position = Vector2(tx, block_y + amt_h + pw * SP_TEXT_GAP)
	coins_txt.add_theme_color_override("font_color", SP_BORDER)
	coins_txt.add_theme_color_override("font_outline_color", SP_BORDER)
	coins_txt.add_theme_constant_override("outline_size", 0)
	panel.add_child(coins_txt)
	
	# ---------- undo / hint / shuffle chips ----------
	if has_powerups:
		var gap := pw * 0.03
		var chip_w := (pw - 2.0 * pad - 2.0 * gap) / 3.0
		var items := [
			[SP_UNDO, "+%d Undo" % int(data["undo"])],
			[SP_HINT, "+%d Hint" % int(data["hint"])],
			[SP_SHUFFLE, "+%d Shuffle" % int(data["shuffle"])],
		]
		for i in range(items.size()):
			var chip := _make_reward_chip(items[i][0], items[i][1], chip_w, chip_h)
			chip.position = Vector2(pad + i * (chip_w + gap), chips_y)
			panel.add_child(chip)

	# ---------- Remove Ads ----------
	if data["ads_removed"]:
		var ads_lbl := _sp_label("Ads Removed", int(pw * 0.065), Vector2(pw, pw * 0.09))
		ads_lbl.position = Vector2(0, ads_y)
		ads_lbl.add_theme_color_override("font_color", TEXT_DARK)
		ads_lbl.add_theme_color_override("font_outline_color", TEXT_DARK)
		ads_lbl.add_theme_constant_override("outline_size", 0)
		panel.add_child(ads_lbl)

	# ---------- OK button (TextureButton: image kheechti nahi) ----------
	var ok := TextureButton.new()
	ok.texture_normal = ok_tex
	ok.ignore_texture_size = true
	ok.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	ok.focus_mode = Control.FOCUS_NONE
	ok.size = Vector2(ok_w, ok_h)
	ok.position = Vector2((pw - ok_w) / 2.0, ok_y)
	ok.pivot_offset = ok.size / 2.0
	panel.add_child(ok)

	var ok_lbl := _sp_label("OK", int(ok_h * 0.40), Vector2(ok_w, ok_h))
	ok_lbl.position = Vector2(0, -ok_h * 0.03)
	ok_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	ok_lbl.add_theme_color_override("font_outline_color", Color(0.12, 0.3, 0.05, 0.95))
	ok_lbl.add_theme_constant_override("outline_size", maxi(3, int(ok_h * 0.10)))
	ok.add_child(ok_lbl)

	UiKit.add_press_bounce(ok)
	ok.pressed.connect(func():
		Analytics.track("purchase_popup_ok", _purchase_params(product_id))
		if _popup != null and is_instance_valid(_popup):
			_popup.queue_free()
		_popup = null
		_animate_coins()
	)

	# ---------- header ribbon (header.png) - sabse upar ----------
	if header_tex != null:
		var header := TextureRect.new()
		header.texture = header_tex
		header.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		header.stretch_mode = TextureRect.STRETCH_SCALE
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.size = Vector2(header_w, header_h)
		header.position = Vector2((pw - header_w) / 2.0, -header_up)
		panel.add_child(header)

	# ---------- pop-in ----------
	panel.scale = Vector2(0.8, 0.8)
	_popup.modulate.a = 0.0
	var t = create_tween().set_parallel(true)
	t.tween_property(_popup, "modulate:a", 1.0, 0.15)
	t.tween_property(panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
# ---------------------------------------------------------------
# IAPManager signal handlers
# ---------------------------------------------------------------

func _on_products_loaded(_prices: Dictionary):
	for pid in buy_buttons.keys():
		if IAPManager.is_pending(pid):
			continue
		if GameData.ads_removed and IAPManager.NON_CONSUMABLE.has(pid):
			continue   # "Owned" hi rahe
		var new_text = IAPManager.get_price_text(pid)
		buy_buttons[pid].text = new_text
		_fit_buy_text(buy_buttons[pid], new_text)
		buy_button_base_text[pid] = new_text

func _reset_buy_button(pid: String) -> void:
	if not buy_buttons.has(pid):
		return
	var b: Button = buy_buttons[pid]
	if not is_instance_valid(b):
		return
	if GameData.ads_removed and IAPManager.NON_CONSUMABLE.has(pid):
		_mark_owned(pid)
		return
	b.disabled = false
	b.text = buy_button_base_text.get(pid, IAPManager.get_price_text(pid))
	_fit_buy_text(b, b.text)
	
# product_id match na ho to jo bhi button "…" par atka hai use wapas normal karo
func _reset_all_pending_buttons() -> void:
	for pid in buy_buttons.keys():
		var b: Button = buy_buttons[pid]
		if is_instance_valid(b) and b.text == "…":
			_reset_buy_button(pid)
			
func _on_buy_pressed(product_id: String):
	if IAPManager.is_pending(product_id):
		return
	if _net != null and not _net.ensure_online():
		return   # popup dikh jayega
	Analytics.track("purchase_click", _purchase_params(product_id))
	IAPManager.purchase(product_id)

func _on_purchase_started(product_id: String):
	_started_here[product_id] = true
	Analytics.track("purchase_started", _purchase_params(product_id))
	if buy_buttons.has(product_id):
		buy_buttons[product_id].text = "…"
		buy_buttons[product_id].disabled = true

func _on_purchase_succeeded(product_id: String):
	if buy_buttons.has(product_id):
		if IAPManager.NON_CONSUMABLE.has(product_id):
			_mark_owned(product_id)
		else:
			buy_buttons[product_id].disabled = false
			buy_buttons[product_id].text = buy_button_base_text.get(product_id, IAPManager.get_price_text(product_id))
			_fit_buy_text(buy_buttons[product_id], buy_buttons[product_id].text)

	# Popup + success event only when the purchase was started on THIS screen.
	if _started_here.has(product_id):
		_started_here.erase(product_id)
		Analytics.track("purchase_success", _purchase_params(product_id))
		_show_success_popup(product_id)
	else:
		_refresh_currency_pills()   # restore / old pending transaction
		
func _on_purchase_failed(product_id: String, message: String):
	_started_here.erase(product_id)
	if buy_buttons.has(product_id):
		_reset_buy_button(product_id)
	else:
		# cancel par product_id khali/alag aaya -> sab pending buttons reset
		_reset_all_pending_buttons()
		_started_here.clear()

	var p := {"product_id": product_id, "message": message}
	if buy_buttons.has(product_id):
		p = _purchase_params(product_id)
		p["message"] = message
	if message.to_lower().contains("cancel"):
		Analytics.track("purchase_cancel", p)
	else:
		Analytics.track("purchase_fail", p)
	_toast(message)

func _on_footer_link(meta) -> void:
	match str(meta):
		"restore":
			Analytics.track("restore_click")
			_toast("Restoring purchases…")
			IAPManager.restore_purchases()
		"terms":
			Analytics.track("terms_click")
			OS.shell_open(TERMS_URL)
		"privacy":
			Analytics.track("privacy_policy_click")
			OS.shell_open(PRIVACY_URL)
			
func _on_restore_finished(restored_ids: Array):
	Analytics.track("restore_finished", {"count": restored_ids.size()})
	_refresh_currency_pills()
	if restored_ids.is_empty():
		_toast("No purchases to restore.")
	else:
		_toast("Purchases restored.")
