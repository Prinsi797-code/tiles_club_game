class_name DailyGiftPopup
extends Control
# Daily gift popup (main menu, once per day).

# Har coin land hone par emit hota hai (total = GameData.coins abhi ka)
signal coin_landed(total: int)

const GIFT_DIR := "res://images/gift/"
const BANNER_IMG := GIFT_DIR + "dailygift.png"
const LID_IMGS := [GIFT_DIR + "red.png", GIFT_DIR + "green.png", GIFT_DIR + "yellow.png"]
const BASE_IMGS := [GIFT_DIR + "red_open.png", GIFT_DIR + "green_open.png", GIFT_DIR + "yellow_open.png"]
const COIN_IMG := "res://images/backgrounds/coin.png"
const CLOSE_IMG := "res://images/backgrounds/close.png"

const FONT_BOLD := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf"

const CARD_COLOR := Color("FBEBD1")
const INK := Color("743D1B")

const REWARD_MIN := 20
const REWARD_MAX := 50

# ---- Box / lid tuning ----
const BOX_W_FRAC := 0.29        # box ki width = card width ka itna hissa
const RIM_FRAC := 0.38          # dhakkan base ke andar kitna baithe (base height ka fraction). Gap dikhe to badhao
const LID_LIFT := 0.75          # khulne par dhakkan kitna upar uthe (box height ka fraction)
const LID_SIDE := 0.18          # dhakkan side me kitna jaaye (box width ka fraction)
const LID_ROT := -22.0          # dhakkan ka tilt (degrees)
const CLOSE_SIZE := 88.0        # cancel (X) button ka size (pehle 60)
const MOUTH_Y := 0.30           # coins base ke kis height se niklein (0 = top, 1 = bottom)

# Coin burst tuning
const COIN_COUNT := 6
const COIN_SIZE_FRAC := 0.45    # coin size = box width ka itna hissa (pehle 0.30)
const COIN_DELAY_STEP := 0.12
const COIN_BURST_TIME := 0.25
const COIN_FLY_TIME := 0.7
const FINISH_DELAY := 2.2
const SHAKE_CYCLES := 4
const SAVE_PATH := "user://daily_gift.cfg"
static var _shown_this_session := false
var _font: Font
var _state := "choose"
var _dim: ColorRect
var _boxes: Array = []
var _chosen: Button
var _chosen_idx := 0
var _title_lbl: Label
var _close_btn: TextureButton
var _pulse_tween: Tween
var _reward := 0
var _landed := 0                      # ab tak kitne coins land ho chuke
var _target_btn: Control = null
var _on_coins_changed: Callable = Callable()   # menu ka coin label update karne ke liye

var _card_x := 0.0
var _card_y := 0.0
var _card_w := 0.0
var _card_h := 0.0
var _box_w := 0.0
var _box_h := 0.0


# ---------------------------------------------------------------
# Once-a-day logic
# ---------------------------------------------------------------

static func _today() -> String:
	return Time.get_date_string_from_system()

static func is_due() -> bool:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return true
	return str(cf.get_value("gift", "last_claim", "")) != _today()

static func _mark_claimed() -> void:
	var cf := ConfigFile.new()
	cf.set_value("gift", "last_claim", _today())
	cf.save(SAVE_PATH)

# target       = coin counter ka control (top-right), jahan coins udkar jayenge
# on_coins     = optional Callable(total:int) - har coin land hone par call hota hai,
#                isme apne MainMenu ka coin label update karo
static func open_if_due(parent: Control, target: Control = null, on_coins: Callable = Callable()) -> void:
	if _shown_this_session or not is_due():
		return
	_shown_this_session = true
	var p := DailyGiftPopup.new()
	p._target_btn = target
	p._on_coins_changed = on_coins
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.z_index = 4096
	parent.add_child(p)

func _layer(tex: Texture2D, pos: Vector2, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.position = pos
	r.size = sz
	r.pivot_offset = sz / 2.0
	return r

var _u := 1.0
var _lid_sz := Vector2.ZERO
var _base_sz := Vector2.ZERO
var _rim := 0.0
var _lid_tex_cache: Array = []
var _base_tex_cache: Array = []


func _prepare_box_metrics() -> void:
	for i in range(3):
		_lid_tex_cache.append(load(LID_IMGS[i]) if ResourceLoader.exists(LID_IMGS[i]) else null)
		_base_tex_cache.append(load(BASE_IMGS[i]) if ResourceLoader.exists(BASE_IMGS[i]) else null)
	var lt: Texture2D = _lid_tex_cache[0]
	var bt: Texture2D = _base_tex_cache[0]
	if lt == null or bt == null:
		_box_h = _box_w
		return
	_u = _box_w / float(lt.get_width())
	_lid_sz = Vector2(lt.get_width(), lt.get_height()) * _u
	_base_sz = Vector2(bt.get_width(), bt.get_height()) * _u
	_rim = _base_sz.y * RIM_FRAC
	_box_h = _base_sz.y + maxf(_lid_sz.y - _rim, 0.0)

func _ready() -> void:
	if ResourceLoader.exists(FONT_BOLD):
		_font = load(FONT_BOLD)
	modulate.a = 0.0
	_build_ui()
	var t := create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.2)

func _label(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_ui() -> void:
	var vp := get_viewport_rect().size

	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	_card_w = minf(vp.x * 0.9, 640.0)
	_box_w = _card_w * BOX_W_FRAC
	_prepare_box_metrics()

	var banner_tex: Texture2D = null
	var banner_w := _card_w * 0.66
	var banner_h := banner_w * 0.41
	if ResourceLoader.exists(BANNER_IMG):
		banner_tex = load(BANNER_IMG)
		banner_h = banner_w * float(banner_tex.get_height()) / maxf(float(banner_tex.get_width()), 1.0)

	var banner_over := banner_h * 0.5
	var title_h := 54.0
	_card_h = banner_h * 0.5 + 12.0 + title_h + 14.0 + _box_h + 44.0
	_card_x = (vp.x - _card_w) / 2.0
	_card_y = (vp.y - _card_h) / 2.0 + banner_over * 0.4

	var card := Panel.new()
	card.position = Vector2(_card_x, _card_y)
	card.size = Vector2(_card_w, _card_h)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD_COLOR
	sb.set_corner_radius_all(40)
	sb.anti_aliasing = true
	card.add_theme_stylebox_override("panel", sb)
	_dim.add_child(card)

	if banner_tex != null:
		var banner := TextureRect.new()
		banner.texture = banner_tex
		banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.position = Vector2((vp.x - banner_w) / 2.0, _card_y - banner_over)
		banner.size = Vector2(banner_w, banner_h)
		_dim.add_child(banner)

	_title_lbl = _label("Choose your reward!", 34, INK)
	_title_lbl.position = Vector2(_card_x, _card_y + banner_h * 0.5 + 12.0)
	_title_lbl.size = Vector2(_card_w, title_h)
	_dim.add_child(_title_lbl)

	var gap := (_card_w - 3.0 * _box_w) / 4.0
	var box_y := _title_lbl.position.y + title_h + 14.0
	for i in range(3):
		_boxes.append(_make_box(i, Vector2(_card_x + gap + i * (_box_w + gap), box_y)))

	_close_btn = TextureButton.new()
	if ResourceLoader.exists(CLOSE_IMG):
		_close_btn.texture_normal = load(CLOSE_IMG)
	_close_btn.ignore_texture_size = true
	_close_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.size = Vector2(CLOSE_SIZE, CLOSE_SIZE)
	_close_btn.position = Vector2(_card_x + _card_w - CLOSE_SIZE * 0.62, _card_y - CLOSE_SIZE * 0.3)
	_close_btn.pressed.connect(_close)
	_dim.add_child(_close_btn)

	card.pivot_offset = card.size / 2.0
	card.scale = Vector2(0.88, 0.88)
	var t := create_tween()
	t.tween_property(card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _make_box(i: int, pos: Vector2) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	b.size = Vector2(_box_w, _box_h)
	b.position = pos
	b.pivot_offset = b.size / 2.0
	b.pressed.connect(_on_box_pressed.bind(i))
	_dim.add_child(b)

	var base_pos := Vector2((_box_w - _base_sz.x) / 2.0, _box_h - _base_sz.y)
	var base := _layer(_base_tex_cache[i], base_pos, _base_sz)
	b.add_child(base)
	b.set_meta("base", base)

	var lid_pos := Vector2((_box_w - _lid_sz.x) / 2.0, base_pos.y + _rim - _lid_sz.y)
	var lid := _layer(_lid_tex_cache[i], lid_pos, _lid_sz)
	b.add_child(lid)
	b.set_meta("lid", lid)
	return b


# ---------------------------------------------------------------
# Interaction
# ---------------------------------------------------------------

func _on_box_pressed(idx: int) -> void:
	match _state:
		"choose":
			_pick(idx)
		"ready":
			_open_box()


func _pick(idx: int) -> void:
	_state = "moving"
	_close_btn.visible = false
	_chosen_idx = idx
	_chosen = _boxes[idx]

	for i in range(_boxes.size()):
		if i == idx:
			continue
		var other: Button = _boxes[i]
		other.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tf := create_tween().set_parallel(true)
		tf.tween_property(other, "modulate:a", 0.0, 0.25)
		tf.tween_property(other, "scale", Vector2(0.6, 0.6), 0.25)

	var target_x := _card_x + (_card_w - _box_w) / 2.0
	var t := create_tween()
	t.tween_property(_chosen, "position:x", target_x, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func():
		_state = "ready"
		_title_lbl.text = "Tap to open!"
		_pulse(_chosen)
	)


func _pulse(node: Control) -> void:
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(node, "scale", Vector2(1.08, 1.08), 0.5).set_trans(Tween.TRANS_SINE)
	_pulse_tween.tween_property(node, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_SINE)


# ---------------------------------------------------------------
# Open animation
# ---------------------------------------------------------------

func _open_box() -> void:
	_state = "opening"
	if _pulse_tween and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_title_lbl.text = ""
	_chosen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chosen.scale = Vector2.ONE

	_grant_reward()

	var t := create_tween()
	for i in range(SHAKE_CYCLES):
		t.tween_property(_chosen, "rotation_degrees", 8.0, 0.06)
		t.tween_property(_chosen, "rotation_degrees", -8.0, 0.12)
	t.tween_property(_chosen, "rotation_degrees", 0.0, 0.06)
	t.parallel().tween_property(_chosen, "scale", Vector2(1.1, 1.1), 0.5)
	t.tween_callback(_burst_open)


func _burst_open() -> void:
	var base: TextureRect = _chosen.get_meta("base")
	var mouth := Vector2(
		_chosen.position.x + _box_w / 2.0,
		_chosen.position.y + base.position.y + _base_sz.y * MOUTH_Y
	)
	_open_lid()

	_chosen.scale = Vector2(1.1, 1.1)
	var pop := create_tween()
	pop.tween_property(_chosen, "scale", Vector2(1.2, 1.2), 0.1)
	pop.tween_property(_chosen, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_spawn_coins(mouth)
	_show_reward_label(_chosen.position + _chosen.size / 2.0)
	get_tree().create_timer(FINISH_DELAY).timeout.connect(_finish)

func _open_lid() -> void:
	var lid: TextureRect = _chosen.get_meta("lid")
	var up := lid.position.y - _box_h * LID_LIFT
	var side := lid.position.x + _box_w * LID_SIDE

	var t := lid.create_tween().set_parallel(true)
	t.tween_property(lid, "position:y", up, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(lid, "position:x", side, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(lid, "rotation_degrees", LID_ROT, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(lid, "modulate:a", 0.0, 0.3).set_delay(0.35)


func _get_coin_destination() -> Vector2:
	var vp := get_viewport_rect().size
	var dest := Vector2(vp.x - 90.0, 120.0)
	if _target_btn != null and is_instance_valid(_target_btn):
		var r := _target_btn.get_global_rect()
		dest = (r.position + r.size / 2.0) - _dim.global_position
	return dest

func _spawn_coins(mouth: Vector2) -> void:
	if not ResourceLoader.exists(COIN_IMG):
		return
	var tex: Texture2D = load(COIN_IMG)
	var cs := _box_w * COIN_SIZE_FRAC
	var dest := _get_coin_destination()

	var peak := Vector2(mouth.x - cs / 2.0, mouth.y - _box_h * 0.7 - cs / 2.0)
	var end_pos := dest - Vector2(cs, cs) / 2.0

	for i in range(COIN_COUNT):
		var c := TextureRect.new()
		c.texture = tex
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.size = Vector2(cs, cs)
		c.pivot_offset = c.size / 2.0
		c.position = mouth - c.size / 2.0
		c.scale = Vector2(0.5, 0.5)
		c.modulate.a = 0.0
		c.z_index = 10
		_dim.add_child(c)

		var delay := 0.15 + i * COIN_DELAY_STEP   # lid khulne ke baad coins

		# NOTE: spin (scale:x) tween hata diya - wahi coin ko chapta kar raha tha.
		var tw := c.create_tween()
		tw.tween_interval(delay)
		tw.tween_property(c, "modulate:a", 1.0, 0.05)
		# burst: upar jaate hue coin poore size (1.0) tak aaye, sidha rahe
		tw.tween_property(c, "position", peak, COIN_BURST_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(c, "scale", Vector2.ONE, COIN_BURST_TIME)
		# fly: counter tak
		tw.tween_property(c, "position", end_pos, COIN_FLY_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(c, "modulate:a", 0.0, 0.15).set_delay(COIN_FLY_TIME - 0.15)
		tw.tween_callback(_on_coin_landed)
		tw.tween_callback(c.queue_free)

# Har coin land hone par uska hissa balance me judta hai
func _on_coin_landed() -> void:
	if _landed >= COIN_COUNT:
		return
	_landed += 1
	var share := _reward / COIN_COUNT                        # integer division
	if _landed == COIN_COUNT:
		share = _reward - share * (COIN_COUNT - 1)           # remainder last coin ko
	GameData.coins += share
	if _landed == COIN_COUNT:
		GameData.save_game()
	coin_landed.emit(GameData.coins)
	if _on_coins_changed.is_valid():
		_on_coins_changed.call(GameData.coins)
	_bump_target()

func _bump_target() -> void:
	if _target_btn == null or not is_instance_valid(_target_btn):
		return
	_target_btn.pivot_offset = _target_btn.size / 2.0
	var b := _target_btn.create_tween()
	b.tween_property(_target_btn, "scale", Vector2(1.12, 1.12), 0.05)
	b.tween_property(_target_btn, "scale", Vector2.ONE, 0.08)

func _show_reward_label(center: Vector2) -> void:
	var lbl := _label("+%d Coins" % _reward, 52, Color(1, 1, 1))
	lbl.add_theme_color_override("font_outline_color", Color("8A4B12"))
	lbl.add_theme_constant_override("outline_size", 10)
	lbl.size = Vector2(_card_w, 70)
	lbl.position = Vector2(_card_x, center.y + _box_h * 0.6)
	lbl.pivot_offset = lbl.size / 2.0
	lbl.scale = Vector2(0.5, 0.5)
	lbl.modulate.a = 0.0
	_dim.add_child(lbl)
	var t := create_tween().set_parallel(true)
	t.tween_property(lbl, "modulate:a", 1.0, 0.2)
	t.tween_property(lbl, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# Ab yaha coins add nahi hote - sirf reward decide hota hai.
# Coins _on_coin_landed me land hone par add honge.
func _grant_reward() -> void:
	_reward = randi_range(REWARD_MIN, REWARD_MAX)
	_landed = 0
	_mark_claimed()

func _finish() -> void:
	if _state == "done":
		return
	_state = "done"
	# Safety: agar koi coin land nahi hua (jaise coin image missing), to bacha hua reward de do
	while _landed < COIN_COUNT:
		_on_coin_landed()
	var t := create_tween()
	t.tween_interval(0.1)
	t.tween_property(self, "modulate:a", 0.0, 0.25)
	t.tween_callback(queue_free)

func _close() -> void:
	if _state != "choose":
		return
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.15)
	t.tween_callback(queue_free)
