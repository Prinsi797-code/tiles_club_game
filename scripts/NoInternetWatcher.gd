class_name NoInternetWatcher
extends Node
# Reusable "No Internet" popup + connectivity watcher.
#
# Use from any screen (Control):
#     _net = NoInternetWatcher.attach(self, func(): _reload())
# - Screen khulte hi aur phir har CHECK_INTERVAL sec me net check hota hai.
# - Net nahi hai  -> popup dikhta hai (nonet.png header + wifi.png icon + Retry).
# - Net wapas aaye -> popup apne aap band, aur on_back_online() call hota hai.
# - Popup ke bahar (dim par) tap -> popup band; net wapas aakar dobara jaane
#   tak firse nahi aata (user screen me atka nahi rahega).

const CHECK_URL := "https://www.google.com/generate_204"
const CHECK_INTERVAL := 4.0
const CHECK_TIMEOUT := 5.0

const HEADER_IMG := "res://images/purchase/nonet.png"      # 1237x473
const WIFI_IMG := "res://images/purchase/wifi.png"
const BTN_IMG := "res://images/backgrounds/level.png"      # green button (same as OK button)
const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf"

const MESSAGE := "Please check your connection and try again."
const TEXT_COLOR := Color("#42210B")
const PANEL_BG := Color(1.0, 0.95, 0.84)
const POPUP_W_FRAC := 0.88         # pehle 0.80 -> popup bada
const POPUP_MAX_W := 640.0         # pehle 560 (iPad/tablet par bhi bada)
const HEADER_W_FRAC := 0.90        # same
const HEADER_UP_FRAC := 0.72       # pehle 0.60 -> header aur upar
const WIFI_FRAC := 0.34            # pehle 0.26 -> wifi icon bada          # wifi icon size / popup width

var online := true                 # last known state
var host: Control
var on_back_online: Callable
var popup: Control = null

var _panel: Control
var _btn_lbl: Label
var _font: Font
var _http: HTTPRequest
var _timer: Timer
var _checking := false
var _retry_pressed := false
var _dismissed := false
var _went_offline := false


static func attach(host_node: Control, back_online: Callable = Callable()) -> NoInternetWatcher:
	var w := NoInternetWatcher.new()
	w.host = host_node
	w.on_back_online = back_online
	host_node.add_child(w)
	return w


func _ready() -> void:
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH)
	_http = HTTPRequest.new()
	_http.timeout = CHECK_TIMEOUT
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)
	_timer = Timer.new()
	_timer.wait_time = CHECK_INTERVAL
	_timer.timeout.connect(check_now)
	add_child(_timer)
	_timer.start()
	check_now()


# Abhi turant net check karo (API "network error" aaye to bhi isse bulao).
func check_now() -> void:
	if _checking:
		return
	_checking = true
	var err := _http.request(CHECK_URL)
	if err != OK:
		_checking = false
		_set_online(false)


# Kisi action (jaise purchase) se pehle: net nahi to popup dikhao, false do.
func ensure_online() -> bool:
	if online:
		return true
	_dismissed = false
	if popup == null:
		_show_popup()
	return false


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_checking = false
	_set_online(result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 400)


func _set_online(ok: bool) -> void:
	online = ok
	if ok:
		var was_off := _went_offline
		_went_offline = false
		_dismissed = false
		_retry_pressed = false
		_close_popup()
		if was_off and on_back_online.is_valid():
			on_back_online.call()
	else:
		_went_offline = true
		if _retry_pressed:
			_retry_pressed = false
			if _btn_lbl != null and is_instance_valid(_btn_lbl):
				_btn_lbl.text = "Retry"
			_shake()
		if popup == null and not _dismissed:
			_show_popup()


# ---------------------------------------------------------------
# Popup
# ---------------------------------------------------------------
func _label(text: String, fs: int, sz: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.size = sz
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", fs)
	return l


func _show_popup() -> void:
	if popup != null or host == null or not is_instance_valid(host):
		return
	var vp := host.get_viewport_rect().size
	var vw := host.size.x if host.size.x > 1.0 else vp.x
	var vh := host.size.y if host.size.y > 1.0 else vp.y

	popup = Control.new()
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup.z_index = 4095
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(popup)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.add_child(dim)

	# Popup ke bahar tap -> band (net wapas aane tak dobara nahi aayega).
	var outside := Button.new()
	outside.flat = true
	outside.focus_mode = Control.FOCUS_NONE
	outside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outside.pressed.connect(func():
		_dismissed = true
		_close_popup()
	)
	popup.add_child(outside)

	# ---------- sizes ----------
	var pw := minf(vw * POPUP_W_FRAC, POPUP_MAX_W)

	var header_tex: Texture2D = load(HEADER_IMG) if ResourceLoader.exists(HEADER_IMG) else null
	var header_w := pw * HEADER_W_FRAC
	var header_h := header_w * 473.0 / 1237.0
	if header_tex != null and header_tex.get_width() > 0:
		header_h = header_w * float(header_tex.get_height()) / float(header_tex.get_width())
	var header_up := header_h * HEADER_UP_FRAC

	var btn_tex: Texture2D = load(BTN_IMG) if ResourceLoader.exists(BTN_IMG) else null
	var btn_aspect := 5.6
	if btn_tex != null and btn_tex.get_height() > 0:
		btn_aspect = float(btn_tex.get_width()) / float(btn_tex.get_height())
	var btn_w := pw * 0.84
	var btn_h := btn_w / btn_aspect
	if btn_h > pw * 0.17:
		btn_h = pw * 0.17
		btn_w = btn_h * btn_aspect

	# ---------- vertical layout ----------
	var y := (header_h - header_up) + pw * 0.02
	var wifi_sz := pw * WIFI_FRAC
	var wifi_y := y
	y += wifi_sz + pw * 0.02

	var msg_fs := int(pw * 0.058)
	var msg_w := pw * 0.82
	var msg_h := msg_fs * 1.35 * 2.0
	var msg_y := y
	y += msg_h + pw * 0.05

	var btn_y := y
	var panel_h := btn_y + btn_h + pw * 0.06

	# ---------- panel ----------
	var panel := Panel.new()
	panel.size = Vector2(pw, panel_h)
	panel.position = Vector2((vw - pw) / 2.0, (vh - panel_h) / 2.0 + header_up * 0.5)
	panel.pivot_offset = panel.size / 2.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP   # panel par tap popup band nahi karta
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.set_border_width_all(0)
	sb.set_corner_radius_all(int(pw * 0.08))
	panel.add_theme_stylebox_override("panel", sb)
	popup.add_child(panel)
	_panel = panel

	# ---------- wifi icon ----------
	if ResourceLoader.exists(WIFI_IMG):
		var wifi := TextureRect.new()
		wifi.texture = load(WIFI_IMG)
		wifi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wifi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		wifi.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wifi.size = Vector2(wifi_sz, wifi_sz)
		wifi.position = Vector2((pw - wifi_sz) / 2.0, wifi_y)
		panel.add_child(wifi)

	# ---------- message ----------
	var msg := _label(MESSAGE, msg_fs, Vector2(msg_w, msg_h))
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.position = Vector2((pw - msg_w) / 2.0, msg_y)
	msg.add_theme_color_override("font_color", TEXT_COLOR)
	msg.add_theme_color_override("font_outline_color", TEXT_COLOR)
	msg.add_theme_constant_override("outline_size", 0)
	panel.add_child(msg)

	# ---------- Retry button ----------
	var btn := TextureButton.new()
	btn.texture_normal = btn_tex
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.focus_mode = Control.FOCUS_NONE
	btn.size = Vector2(btn_w, btn_h)
	btn.position = Vector2((pw - btn_w) / 2.0, btn_y)
	btn.pivot_offset = btn.size / 2.0
	panel.add_child(btn)

	_btn_lbl = _label("Retry", int(btn_h * 0.40), Vector2(btn_w, btn_h))
	_btn_lbl.position = Vector2(0, -btn_h * 0.03)
	_btn_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	_btn_lbl.add_theme_color_override("font_outline_color", Color(0.12, 0.3, 0.05, 0.95))
	_btn_lbl.add_theme_constant_override("outline_size", maxi(3, int(btn_h * 0.10)))
	btn.add_child(_btn_lbl)

	UiKit.add_press_bounce(btn)
	btn.pressed.connect(_on_retry_pressed)

	# ---------- header (nonet.png) - sabse upar ----------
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
	popup.modulate.a = 0.0
	var t := create_tween().set_parallel(true)
	t.tween_property(popup, "modulate:a", 1.0, 0.15)
	t.tween_property(panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_retry_pressed() -> void:
	if _retry_pressed:
		return
	_retry_pressed = true
	if _btn_lbl != null and is_instance_valid(_btn_lbl):
		_btn_lbl.text = "..."
	check_now()


# Retry ke baad bhi net nahi: popup halka sa hilta hai.
func _shake() -> void:
	if _panel == null or not is_instance_valid(_panel):
		return
	var x := _panel.position.x
	var t := create_tween()
	t.tween_property(_panel, "position:x", x - 10.0, 0.05)
	t.tween_property(_panel, "position:x", x + 10.0, 0.05)
	t.tween_property(_panel, "position:x", x - 6.0, 0.05)
	t.tween_property(_panel, "position:x", x, 0.05)


func _close_popup() -> void:
	if popup == null or not is_instance_valid(popup):
		popup = null
		return
	var p := popup
	popup = null
	_panel = null
	_btn_lbl = null
	var t := create_tween()
	t.tween_property(p, "modulate:a", 0.0, 0.14)
	t.finished.connect(func(): p.queue_free())
