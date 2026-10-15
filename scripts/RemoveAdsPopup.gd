class_name RemoveAdsPopup
extends Control
# "REMOVE ADS SALE" popup. Opened by tapping the sale icon on the main screen.
#   RemoveAdsPopup.open(self)

const BG_IMG := "res://images/sales/bg.png"
const HEADER_IMG := "res://images/sales/header.png"
const COINS_IMG := "res://images/sales/coins.png"
const ADS_IMG := "res://images/sales/ads.png"
const RIBBON_IMG := "res://images/sales/bg1.png"
const BTN_BG_IMG := "res://images/backgrounds/level.png"
const CLOSE_IMG := "res://images/backgrounds/close.png"
const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-ExtraBold.ttf"

const TITLE_TEXT := "REMOVE ADS SALE"
const SHOW_TITLE_ON_HEADER := false    # true = draw "REMOVE ADS SALE" text over header.png
const CLOSE_IN := 0.95       # bigger = close button more to the left
const CLOSE_RAISE := 0.10    # bigger = higher, smaller (or negative) = lower
const COINS_TEXT := "x400"             # "" if coins.png already has the text
# Product in IAPManager / App Store Connect (see IAPManager.REMOVE_ADS_SALE_ID)
const PRODUCT_ID := "remove_ads_sale_pack"

var _timer_lbl: Label
var _price_lbl: Label
var _acc := 0.0
var _closing := false
var _buying := false


static func open(parent: Node) -> void:
	var p = RemoveAdsPopup.new()
	p.z_index = 3000
	parent.add_child(p)


func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null


func _aspect(tex: Texture2D, fallback: float) -> float:
	if tex == null:
		return fallback
	return float(tex.get_height()) / maxf(float(tex.get_width()), 1.0)


func _img(parent: Control, tex: Texture2D, pos: Vector2, sz: Vector2) -> TextureRect:
	var r = TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.position = pos
	r.size = sz
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _label(parent: Control, text: String, rect: Rect2, font: Font, fsize: int, color: Color, outline_color: Color, outline: int) -> Label:
	var l = Label.new()
	l.text = text
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline_color)
	l.add_theme_constant_override("outline_size", outline)
	parent.add_child(l)
	return l


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	IAPManager.purchase_succeeded.connect(_on_purchase_succeeded)
	IAPManager.purchase_failed.connect(_on_purchase_failed)
	IAPManager.products_loaded.connect(_on_products_loaded)
	var vp = get_viewport_rect().size
	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	# ---------- card ----------
	var bg_tex = _tex(BG_IMG)
	var pw = minf(vp.x * 0.92, 640.0)
	var ph = pw * _aspect(bg_tex, 0.6)
	var header_tex = _tex(HEADER_IMG)
	var hw = pw * 0.84
	var hh = hw * _aspect(header_tex, 0.2)

	var panel = Control.new()
	panel.size = Vector2(pw, ph)
	panel.position = Vector2((vp.x - pw) / 2.0, (vp.y - ph) / 2.0 + hh * 0.1)
	panel.pivot_offset = panel.size / 2.0
	add_child(panel)

	if bg_tex:
		_img(panel, bg_tex, Vector2.ZERO, Vector2(pw, ph))
	else:
		var fb = Panel.new()
		fb.size = Vector2(pw, ph)
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color("F4C84A")
		sb.set_corner_radius_all(40)
		fb.add_theme_stylebox_override("panel", sb)
		panel.add_child(fb)

	# ---------- left: coins ----------
	var coins_tex = _tex(COINS_IMG)
	var cw = pw * 0.40
	var ch = cw * _aspect(coins_tex, 0.8)
	if ch > ph * 0.50:
		ch = ph * 0.50
		cw = ch / _aspect(coins_tex, 0.8)
	var cx = pw * 0.26 - cw / 2.0
	var cy = ph * 0.22
	if coins_tex:
		_img(panel, coins_tex, Vector2(cx, cy), Vector2(cw, ch))
	if COINS_TEXT != "":
		_label(panel, COINS_TEXT, Rect2(cx, cy + ch * 0.74, cw, ch * 0.24), font, int(ph * 0.085), Color(1.0, 0.9, 0.3), Color(0.35, 0.18, 0.02), 8)

	# ---------- right: "no ads" icon + price button ----------
	var rcx = pw * 0.74
	var ads_tex = _tex(ADS_IMG)
	var aw = pw * 0.28
	var ah = aw * _aspect(ads_tex, 1.0)
	if ah > ph * 0.36:
		ah = ph * 0.36
		aw = ah / _aspect(ads_tex, 1.0)
	if ads_tex:
		_img(panel, ads_tex, Vector2(rcx - aw / 2.0, ph * 0.16), Vector2(aw, ah))

	var btn_tex = _tex(BTN_BG_IMG)
	var bw = pw * 0.34
	var bh = bw * _aspect(btn_tex, 0.3)
	var btn = Button.new()
	btn.size = Vector2(bw, bh)
	btn.position = Vector2(rcx - bw / 2.0, ph * 0.16 + ah + ph * 0.05)
	btn.focus_mode = Control.FOCUS_NONE
	var empty = StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(state, empty)
	panel.add_child(btn)
	if btn_tex:
		var bimg = TextureRect.new()
		bimg.texture = btn_tex
		bimg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bimg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bimg.stretch_mode = TextureRect.STRETCH_SCALE
		bimg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bimg)
	var price = Label.new()
	_price_lbl = price
	price.text = IAPManager.get_price_text(PRODUCT_ID)
	price.set_anchors_preset(Control.PRESET_FULL_RECT)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		price.add_theme_font_override("font", font)
	price.add_theme_font_size_override("font_size", int(bh * 0.5))
	price.add_theme_color_override("font_color", Color(1, 1, 1))
	price.add_theme_color_override("font_outline_color", Color("3F5E2C"))
	price.add_theme_constant_override("outline_size", maxi(6, int(bh * 0.14)))
	btn.add_child(price)
	btn.pressed.connect(_on_buy)

	# ---------- bottom ribbon: limited time ----------
	var rib_tex = _tex(RIBBON_IMG)
	var rw = pw * 1.02
	var rh = rw * _aspect(rib_tex, 0.127)
	var rpos = Vector2(-(rw - pw) / 2.0, ph - rh * 0.6)
	if rib_tex:
		_img(panel, rib_tex, rpos, Vector2(rw, rh))
	_timer_lbl = _label(panel, "", Rect2(rpos, Vector2(rw, rh)), font, int(rh * 0.36), Color(1, 1, 1), Color(0.45, 0.02, 0.02), 5)
	_update_timer()

	# ---------- header (title) ----------
	if header_tex:
		_img(panel, header_tex, Vector2((pw - hw) / 2.0, -hh * 0.55), Vector2(hw, hh))
	if SHOW_TITLE_ON_HEADER:
		_label(panel, TITLE_TEXT, Rect2((pw - hw) / 2.0, -hh * 0.55, hw, hh), font, int(hh * 0.42), Color(1, 1, 1), Color(0.04, 0.1, 0.28), 8)

	# ---------- close (X) ----------
	var cs = pw * 0.11
	var close_btn = TextureButton.new()
	var close_tex = _tex(CLOSE_IMG)
	if close_tex:
		close_btn.texture_normal = close_tex
	close_btn.ignore_texture_size = true
	close_btn.stretch_mode = TextureButton.STRETCH_SCALE
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.size = Vector2(cs, cs)
	close_btn.position = Vector2(pw - cs * CLOSE_IN, -cs * CLOSE_RAISE)
	panel.add_child(close_btn)
	close_btn.pressed.connect(_close)

	panel.scale = Vector2(0.7, 0.7)
	create_tween().tween_property(panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_acc += delta
	if _acc >= 0.5:
		_acc = 0.0
		_update_timer()


func _update_timer() -> void:
	var secs = SaleOffer.remaining_seconds()
	if secs <= 0:
		_close()
		return
	var h = secs / 3600
	var m = (secs % 3600) / 60
	_timer_lbl.text = "limited Time : %dh %02dm" % [h, m]


func _on_buy() -> void:
	if _buying:
		return
	_buying = true
	IAPManager.purchase(PRODUCT_ID)


func _on_products_loaded(_prices: Dictionary) -> void:
	# real localized price from the App Store
	if _price_lbl:
		_price_lbl.text = IAPManager.get_price_text(PRODUCT_ID)


func _on_purchase_succeeded(pid: String) -> void:
	# IAPManager already gave the coins + switched ads off
	if pid == PRODUCT_ID:
		_close()


func _on_purchase_failed(pid: String, _message: String) -> void:
	if pid == PRODUCT_ID:
		_buying = false


func _close() -> void:
	if _closing:
		return
	_closing = true
	var t = create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.15)
	await t.finished
	queue_free()
