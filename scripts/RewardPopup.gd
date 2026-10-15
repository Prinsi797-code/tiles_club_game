extends Control
# "Gift" popup with a random powerup (hint / shuffle / back) and a
# COLLECT button. Shown every 2-3 completed levels or daily challenges
# (see GameData.register_reward_progress).
#
#   const RewardPopupScript = preload("res://scripts/RewardPopup.gd")
#   RewardPopupScript.open(parent_node, on_collected_callable)

const ICONS := {
	"hint": "res://images/backgrounds/magic.png",
	"shuffle": "res://images/backgrounds/suffle.png",
	"undo": "res://images/backgrounds/back.png",
}
const NAMES := {"hint": "Hint", "shuffle": "Shuffle", "undo": "Back"}
const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-ExtraBold.ttf"

# ---- design ----
const CARD_COLOR := Color("FBEBD1")
const CARD_RADIUS := 41
const HEADER_IMG := "res://images/gift/header.png"        # 1176 x 480
const HEADER_WIDTH := 1.0                                  # fraction of card width
const CLOSE_RAISE := 0.45                                  # bigger = close button higher
const BTN_BG_IMG := "res://images/backgrounds/level.png"
const CLOSE_IMG := "res://images/backgrounds/close.png"
const TEXT_COLOR := Color(1, 1, 1)
const TEXT_OUTLINE_COLOR := Color("3F5E2C")
# false = X just closes the popup (no reward), true = X also gives the reward
const CLOSE_GIVES_REWARD := false

var _reward: Dictionary = {}
var _on_done: Callable
var _collected := false


static func open(parent: Node, on_done: Callable = Callable()) -> void:
	var p = (load("res://scripts/RewardPopup.gd") as GDScript).new()
	p._on_done = on_done
	p._reward = GameData.roll_powerup_reward()
	p.z_index = 3000
	parent.add_child(p)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vp = get_viewport_rect().size
	var u = minf(vp.x, vp.y * 0.55)
	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	# ---------- card ----------
	var pw = u * 0.82
	var ph = pw * 1.0
	var header_w = pw * HEADER_WIDTH   # 1.0 = same width as the card
	var header_h = header_w * 480.0 / 1176.0
	var panel = Panel.new()
	panel.size = Vector2(pw, ph)
	# shift down a bit so the header sticking out on top stays centred
	panel.position = Vector2((vp.x - pw) / 2.0, (vp.y - ph) / 2.0 + header_h * 0.25)
	panel.pivot_offset = panel.size / 2.0
	var sb = StyleBoxFlat.new()
	sb.bg_color = CARD_COLOR
	sb.set_corner_radius_all(CARD_RADIUS)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 12
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var t: String = str(_reward.get("type", "hint"))
	var amount: int = int(_reward.get("amount", 1))

	# ---------- "+1 Shuffle" (white text, green border) ----------
	var lbl = Label.new()
	lbl.text = "+%d %s" % [amount, NAMES[t]]
	lbl.position = Vector2(0, ph * 0.16)
	lbl.size = Vector2(pw, ph * 0.14)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", int(u * 0.075))
	lbl.add_theme_color_override("font_color", TEXT_COLOR)
	lbl.add_theme_color_override("font_outline_color", TEXT_OUTLINE_COLOR)
	lbl.add_theme_constant_override("outline_size", 12)
	if font:
		lbl.add_theme_font_override("font", font)
	panel.add_child(lbl)

	# ---------- icon ----------
	var icon_size = ph * 0.32
	var icon = TextureRect.new()
	if ResourceLoader.exists(ICONS[t]):
		icon.texture = load(ICONS[t])
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(icon_size, icon_size)
	icon.position = Vector2((pw - icon_size) / 2.0, ph * 0.33)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)

	# ---------- Collect button (level.png background) ----------
	var bw = pw * 0.6
	var bh = bw * 0.30
	if ResourceLoader.exists(BTN_BG_IMG):
		var btex: Texture2D = load(BTN_BG_IMG)
		bh = bw * float(btex.get_height()) / maxf(float(btex.get_width()), 1.0)
	var btn = Button.new()
	btn.size = Vector2(bw, bh)
	btn.position = Vector2((pw - bw) / 2.0, ph * 0.72)
	btn.focus_mode = Control.FOCUS_NONE
	var empty = StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(state, empty)
	panel.add_child(btn)

	if ResourceLoader.exists(BTN_BG_IMG):
		var bimg = TextureRect.new()
		bimg.texture = load(BTN_BG_IMG)
		bimg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bimg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bimg.stretch_mode = TextureRect.STRETCH_SCALE
		bimg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bimg)

	var btxt = Label.new()
	btxt.text = "Collect"
	btxt.set_anchors_preset(Control.PRESET_FULL_RECT)
	btxt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btxt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btxt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btxt.add_theme_font_size_override("font_size", int(bh * 0.5))
	btxt.add_theme_color_override("font_color", TEXT_COLOR)
	btxt.add_theme_color_override("font_outline_color", TEXT_OUTLINE_COLOR)
	btxt.add_theme_constant_override("outline_size", maxi(6, int(bh * 0.14)))
	if font:
		btxt.add_theme_font_override("font", font)
	btn.add_child(btxt)
	btn.pressed.connect(_collect)

	# ---------- header image (sticks out above the card) ----------
	if ResourceLoader.exists(HEADER_IMG):
		var header = TextureRect.new()
		header.texture = load(HEADER_IMG)
		header.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		header.stretch_mode = TextureRect.STRETCH_SCALE
		header.size = Vector2(header_w, header_h)
		header.position = Vector2((pw - header_w) / 2.0, -header_h * 0.62)
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(header)

	# ---------- close (X) button, top-right ----------
	var cs = u * 0.095
	var close_btn = TextureButton.new()
	if ResourceLoader.exists(CLOSE_IMG):
		close_btn.texture_normal = load(CLOSE_IMG)
	close_btn.ignore_texture_size = true
	close_btn.stretch_mode = TextureButton.STRETCH_SCALE
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.size = Vector2(cs, cs)
	close_btn.position = Vector2(pw - cs * 0.8, -cs * CLOSE_RAISE)
	panel.add_child(close_btn)
	close_btn.pressed.connect(_close)

	panel.scale = Vector2(0.7, 0.7)
	create_tween().tween_property(panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	SoundManager.play_success()


func _collect() -> void:
	if _collected:
		return
	_collected = true
	GameData.grant_powerup_reward(_reward)
	if _on_done.is_valid():
		_on_done.call()
	queue_free()


func _close() -> void:
	if _collected:
		return
	if CLOSE_GIVES_REWARD:
		_collect()
		return
	_collected = true
	if _on_done.is_valid():
		_on_done.call()
	queue_free()
