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
const MEDIUM_THICKEN_U := 0.0   # extra stroke on Medium text (0 = pure Medium; try 0.4 for a touch bolder)
var _font: Font
var _font_regular: Font
var _font_medium: Font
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


func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Same fallback GameScreen uses: a 0x0 size read here would collapse
	# the whole page, so use the viewport rect if layout hasn't run yet.
	var vp = get_viewport_rect().size
	var vw = size.x if size.x > 1.0 else vp.x
	var vh = size.y if size.y > 1.0 else vp.y

	# splash.png behind everything (no dim - it's the same art as the menu).
	UiKit.add_image_background(self, Color(0.15, 0.35, 0.55), BG_IMG)

	is_phone = vw <= PHONE_MAX_W
	var card_w = minf(vw - 2.0 * SIDE_MARGIN, MAX_CARD_W)
	u = card_w / DESIGN_CARD_W

	# ---------- Header: back button (left) + coin pill (right) ----------
	var hdr_btn_sz = 96.0
	var back_btn = UiKit.make_image_button(Vector2(20, UiKit.HEADER_TOP), hdr_btn_sz, BACK_IMG, "<")
	back_btn.pressed.connect(func():
		Analytics.track("shop_back")
		GameData.goto_scene("res://scenes/MainMenu.tscn")
	)
	add_child(back_btn)
	_build_coin_pill(vw, hdr_btn_sz)

	# ---------- Scrollable body ----------
	var list_top = UiKit.HEADER_TOP + hdr_btn_sz + 18.0
	var scroll = UiKit.make_centered_scroll(Vector2(0, list_top), Vector2(vw, vh - list_top))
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

	# Restore purchases
	var restore_btn = Button.new()
	restore_btn.text = ""
	_apply_font(restore_btn)
	restore_btn.custom_minimum_size = Vector2(0, 56.0 * u)
	restore_btn.add_theme_font_size_override("font_size", int(round(15.0 * u)))
	restore_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	restore_btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	restore_btn.add_theme_constant_override("outline_size", 4)
	restore_btn.focus_mode = Control.FOCUS_NONE
	restore_btn.flat = true
	restore_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	restore_btn.pressed.connect(func():
		Analytics.track("restore_click")
		_toast("Restoring purchases…")
		IAPManager.restore_purchases()
	)
	UiKit.add_press_bounce(restore_btn)
	list.add_child(restore_btn)

	# Breathing room under the last item (home indicator / ad strip).
	var bottom_space = Control.new()
	bottom_space.custom_minimum_size = Vector2(0, UiKit.safe_bottom(self) + 24.0)
	bottom_space.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(bottom_space)

	# ---------- Toast ----------
	toast_label = Label.new()
	toast_label.text = ""
	_apply_font(toast_label)
	toast_label.position = Vector2(0, vh - 110)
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
	var pill_w = 176.0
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
	var buy_btn = _make_buy_button(product_id)
	_put(card, buy_btn, DESIGN_CARD_W - 10 - BUY_W, 14, BUY_W, BUY_H)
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
	return card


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
func _fit_buy_text(btn: Button, text: String) -> void:
	var n = text.length()
	var f = 15.0
	if n > 9:
		f = 9.5
	elif n > 7:
		f = 11.0
	elif n > 5:
		f = 12.5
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


func _show_success_popup(product_id: String) -> void:
	if _popup != null and is_instance_valid(_popup):
		_popup.queue_free()

	_popup = Control.new()
	_popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_popup)

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.add_child(dim)

	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(center)

	var panel = PanelContainer.new()
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.95, 0.84)
	sb.border_color = Color(0.93, 0.55, 0.38)
	sb.set_border_width_all(max(2, int(round(3.0 * u))))
	sb.set_corner_radius_all(int(round(22.0 * u)))
	sb.content_margin_left = 22.0 * u
	sb.content_margin_right = 22.0 * u
	sb.content_margin_top = 22.0 * u
	sb.content_margin_bottom = 22.0 * u
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(300.0 * u, 0)
	center.add_child(panel)

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", int(round(12.0 * u)))
	panel.add_child(vb)

	var title = _make_label("Purchase Successful!", 24.0, TEXT_DARK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.custom_minimum_size = Vector2(0, 34.0 * u)
	vb.add_child(title)

	var body = _make_label(_reward_text(product_id), 20.0, TEXT_DARK, false, true)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(body)

	# OK button (same green button art as the price buttons)
	var ok = Button.new()
	ok.text = "OK"
	_apply_font(ok)
	ok.focus_mode = Control.FOCUS_NONE
	ok.custom_minimum_size = Vector2(0, 46.0 * u)
	ok.add_theme_font_size_override("font_size", int(round(20.0 * u)))
	ok.add_theme_color_override("font_color", Color(1, 1, 1))
	ok.add_theme_color_override("font_outline_color", Color(0.12, 0.3, 0.05, 0.95))
	ok.add_theme_constant_override("outline_size", int(round(3.0 * u)))
	if ResourceLoader.exists(BUY_BTN):
		var st = StyleBoxTexture.new()
		st.texture = load(BUY_BTN)
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			ok.add_theme_stylebox_override(state, st)
	UiKit.add_press_bounce(ok)
	ok.pressed.connect(func():
		Analytics.track("purchase_popup_ok", _purchase_params(product_id))
		if _popup != null and is_instance_valid(_popup):
			_popup.queue_free()
		_popup = null
		_animate_coins()   # coins now count up in the pill
	)
	vb.add_child(ok)

	# pop-in animation
	panel.pivot_offset = panel.get_combined_minimum_size() / 2.0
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
		if not IAPManager.is_pending(pid):
			var new_text = IAPManager.get_price_text(pid)
			buy_buttons[pid].text = new_text
			_fit_buy_text(buy_buttons[pid], new_text)
			buy_button_base_text[pid] = new_text


func _on_buy_pressed(product_id: String):
	if IAPManager.is_pending(product_id):
		return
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
		buy_buttons[product_id].disabled = false
		buy_buttons[product_id].text = buy_button_base_text.get(product_id, IAPManager.get_price_text(product_id))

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
		buy_buttons[product_id].disabled = false
		buy_buttons[product_id].text = buy_button_base_text.get(product_id, IAPManager.get_price_text(product_id))

	var p := _purchase_params(product_id)
	p["message"] = message
	if message.begins_with("Purchase cancelled"):
		Analytics.track("purchase_cancel", p)
	else:
		Analytics.track("purchase_fail", p)
	_toast(message)


func _on_restore_finished(_restored_ids: Array):
	Analytics.track("restore_finished")
	_refresh_currency_pills()
	_toast("Restore finished.")
