class_name NotificationPopup
extends Control

signal closed

const BG_COLOR := Color("FBEBD1")
const BELL_IMAGE := "res://images/backgrounds/notification1.png"
const BELL_SIZE := 150.0

const ALLOW_BG := "res://images/backgrounds/level.png"
const ALLOW_W := 380.0
const ALLOW_FONT_SIZE := 56
const ALLOW_OUTLINE := 14

const FONT_EXTRABOLD := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-ExtraBold.ttf"
const FONT_BOLD := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf"
const FONT_MEDIUM := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-Medium.ttf"

const TITLE_SIZE := 58
const TITLE_COLOR := Color("4A2118")     # dark brown
const SUB_SIZE := 32
const SUB_LINE_SPACING := -12            # lines ke beech ka gap (aur kam: -16)
const SUB_COLOR := Color("7A4237")       # reddish brown
const LATER_SIZE := 34
const LATER_COLOR := Color("7A4237")

const BLUR_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur : hint_range(0.0, 6.0) = 3.0;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 0.30);
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, blur).rgb;
	COLOR = vec4(mix(c, tint.rgb, tint.a), 1.0);
}
"""

var _on_done: Callable
var _card: PanelContainer
var _closing := false

static func show_if_due(parent: Node) -> void:
	var dn = parent.get_node_or_null("/root/DailyNotif")
	if dn == null:
		push_warning("NotificationPopup: DailyNotif autoload add nahi hai")
		return
	if dn.is_allowed() or dn.has_asked():
		return
	if dn.last_shown() == Time.get_date_string_from_system():
		return
	dn.mark_shown_today()
	await parent.get_tree().create_timer(1.0).timeout
	if not is_instance_valid(parent):
		return
	var p = open(parent, Callable())
	await p.closed

static func open(parent: Node, on_done: Callable = Callable()) -> NotificationPopup:
	var p = NotificationPopup.new()
	p._on_done = on_done
	parent.add_child(p)
	return p

static func _font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path)
	return null

func _style_label(ctrl: Control, font: Font, size: int, color: Color, outline: int = 0, outline_color: Color = Color(0, 0, 0, 0)) -> void:
	if font:
		ctrl.add_theme_font_override("font", font)
	ctrl.add_theme_font_size_override("font_size", size)
	ctrl.add_theme_color_override("font_color", color)
	ctrl.add_theme_constant_override("outline_size", outline)
	if outline > 0:
		ctrl.add_theme_color_override("font_outline_color", outline_color)

func _make_allow_button() -> Control:
	if not ResourceLoader.exists(ALLOW_BG):
		var fb = SplashArt.make_green_button("Allow", Vector2(360, 88), 40)
		fb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		fb.pressed.connect(_on_allow)
		return fb

	var tex: Texture2D = load(ALLOW_BG)
	var bw = ALLOW_W
	var bh = bw * float(tex.get_height()) / max(float(tex.get_width()), 1.0)

	var btn = Button.new()
	btn.custom_minimum_size = Vector2(bw, bh)
	btn.size = Vector2(bw, bh)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.focus_mode = Control.FOCUS_NONE
	btn.pivot_offset = Vector2(bw / 2.0, bh / 2.0)
	var empty = StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(state, empty)

	var img = TextureRect.new()
	img.texture = tex
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_SCALE
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(img)

	var lbl = Label.new()
	lbl.text = "Allow"
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(lbl, _font(FONT_EXTRABOLD), ALLOW_FONT_SIZE, Color(1, 1, 1), ALLOW_OUTLINE, Color("#3F5E2C"))
	btn.add_child(lbl)

	btn.pressed.connect(_on_allow)
	return btn


func _ready():
	z_index = 100
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var extrabold = _font(FONT_EXTRABOLD)
	if extrabold == null:
		extrabold = _font(FONT_BOLD)
	var medium = _font(FONT_MEDIUM)

	var sh = Shader.new()
	sh.code = BLUR_SHADER
	var mat = ShaderMaterial.new()
	mat.shader = sh
	var blur_rect = ColorRect.new()
	blur_rect.material = mat
	blur_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blur_rect)
	blur_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var vw = get_viewport_rect().size.x
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(min(620.0, vw - 70.0), 0)
	var sb = StyleBoxFlat.new()
	sb.bg_color = BG_COLOR                      # #FBEBD1
	sb.set_corner_radius_all(44)
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	sb.content_margin_top = 36
	sb.content_margin_bottom = 30
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 14
	_card.add_theme_stylebox_override("panel", sb)
	center.add_child(_card)

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_child(vb)

	if ResourceLoader.exists(BELL_IMAGE):
		var bell = TextureRect.new()
		bell.texture = load(BELL_IMAGE)
		bell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bell.custom_minimum_size = Vector2(BELL_SIZE, BELL_SIZE)
		bell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(bell)
	else:
		var bell_fb = Label.new()
		bell_fb.text = "🔔"
		bell_fb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bell_fb.add_theme_font_size_override("font_size", 96)
		vb.add_child(bell_fb)

	var title = Label.new()
	title.text = "Stay Updated!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(title, extrabold, TITLE_SIZE, TITLE_COLOR, 3, TITLE_COLOR)
	vb.add_child(title)

	var body = Label.new()
	body.text = "Turn on notifications to get\nevent updates, free rewards\nand more!"
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(body, medium, SUB_SIZE, SUB_COLOR)
	body.add_theme_constant_override("line_spacing", SUB_LINE_SPACING)
	vb.add_child(body)

	var gap = Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	vb.add_child(gap)

	vb.add_child(_make_allow_button())

	var later = Button.new()
	later.text = "Maybe Later"
	later.flat = true
	later.focus_mode = Control.FOCUS_NONE
	_style_label(later, extrabold, LATER_SIZE, LATER_COLOR, 2, LATER_COLOR)
	later.add_theme_color_override("font_hover_color", LATER_COLOR)
	later.add_theme_color_override("font_pressed_color", LATER_COLOR.lightened(0.3))
	later.pressed.connect(_on_later)
	vb.add_child(later)

	# pop-in
	modulate.a = 0.0
	await get_tree().process_frame
	_card.pivot_offset = _card.size / 2.0
	_card.scale = Vector2(0.85, 0.85)
	var t = create_tween().set_parallel(true)
	t.tween_property(self, "modulate:a", 1.0, 0.2)
	t.tween_property(_card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_allow():
	if _closing:
		return
	# dialog ke dauran aane wale PAUSE/RESUME ko background na maane
	AdManager.suppress_appopen(120.0)
	var dn = get_node_or_null("/root/DailyNotif")
	if dn:
		dn.request_permission()
	_finish()

func _on_later():
	if _closing:
		return
	_finish()

func _finish():
	_closing = true
	var t = create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.18)
	await t.finished
	if _on_done.is_valid():
		_on_done.call()
	closed.emit()
	queue_free()
