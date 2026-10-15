extends Control

const BG_IMG := "res://images/backgrounds/splash.png"
const BG_OPACITY := 0.30
const BASE_COLOR := Color(0.02, 0.05, 0.14, 1.0)

const CENTER_IMG := "res://images/backgrounds/levelcomplete.png"
const HOME_IMG := "res://images/backgrounds/mainhome.png"
const NEXT_BTN_IMG := "res://images/backgrounds/levelcom.png"
const FONT_PATH := "res://fonts/Baloo_Bhai_2/static/BalooBhai2-ExtraBold.ttf"
const CHAPTER_GIFT_COINS := 20
const RewardPopupScript = preload("res://scripts/RewardPopup.gd")
const NEXT_STARTS_LEVEL := true

var _done := false

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)
	SoundManager.play_success()
	if GameData.pending_reward_popup:
		GameData.pending_reward_popup = false
		get_tree().create_timer(0.9).timeout.connect(func():
			RewardPopupScript.open(self)
		)

func _build_ui():
	var next_level: int = GameData.level
	var completed_level: int = maxi(1, next_level - 1)

	var world_idx = GameData.get_world_index_for_level(completed_level)
	var chapter_idx = GameData.get_chapter_index_for_level(world_idx, completed_level)
	var chapter_range = GameData.get_chapter_range(world_idx, chapter_idx)
	var is_chapter_complete = chapter_range.y - completed_level <= 0

	var vp = get_viewport_rect().size
	var vw = size.x if size.x > 1.0 else vp.x
	var vh = size.y if size.y > 1.0 else vp.y
	var u = minf(vw, vh * 0.55)

	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null

	# ---------- Background: dark base + splash.png at low opacity ----------
	var base = ColorRect.new()
	base.color = BASE_COLOR
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	if ResourceLoader.exists(BG_IMG):
		var bg = TextureRect.new()
		bg.texture = load(BG_IMG)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.modulate.a = BG_OPACITY
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg)

	# ---------- One vertical stack, centred on screen ----------
	var stack = VBoxContainer.new()
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", int(u * 0.04))
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)

	# ---------- Title ----------
	var title_lbl = Label.new()
	title_lbl.text = "Level %d\nComplete Ready\nfor Level %d?" % [completed_level, next_level]
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", int(u * 0.07))
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.1, 0.28, 1.0))
	title_lbl.add_theme_constant_override("outline_size", maxi(4, int(u * 0.011)))
	title_lbl.add_theme_constant_override("line_spacing", -int(u * 0.01))
	if font:
		title_lbl.add_theme_font_override("font", font)
	stack.add_child(title_lbl)

	# ---------- Centre art: stars + "Level Complete" ----------
	var img_w = minf(u * 0.9, 640.0)
	var img_h = img_w * 512.0 / 728.0
	if ResourceLoader.exists(CENTER_IMG):
		var tex: Texture2D = load(CENTER_IMG)
		img_h = img_w * float(tex.get_height()) / float(tex.get_width())
		var art = TextureRect.new()
		art.texture = tex
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.custom_minimum_size = Vector2(img_w, img_h)
		art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		art.pivot_offset = Vector2(img_w / 2.0, img_h / 2.0)
		art.scale = Vector2(0.6, 0.6)
		stack.add_child(art)
		create_tween().tween_property(art, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if is_chapter_complete:
		GameData.coins += CHAPTER_GIFT_COINS
		GameData.save_game()

	GameData.pending_level_coins = 0

	# Breathing room between the art and the buttons.
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, u * 0.05)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(spacer)

	# ---------- Bottom row: home + LEVEL N+1 ----------
	var home_w = u * 0.19
	var home_h = home_w * 512.0 / 472.0
	var next_w = u * 0.56
	var next_h = next_w * 512.0 / 1792.0

	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(u * 0.03))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(row)

	var home_btn = TextureButton.new()
	home_btn.ignore_texture_size = true
	home_btn.stretch_mode = TextureButton.STRETCH_SCALE
	home_btn.focus_mode = Control.FOCUS_NONE
	if ResourceLoader.exists(HOME_IMG):
		home_btn.texture_normal = load(HOME_IMG)
	home_btn.custom_minimum_size = Vector2(home_w, home_h)
	home_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(home_btn)
	UiKit.add_press_bounce(home_btn)
	home_btn.pressed.connect(func():
		if _done:
			return
		_done = true
		GameData.goto_scene("res://scenes/MainMenu.tscn")
	)

	var next_btn = TextureButton.new()
	next_btn.ignore_texture_size = true
	next_btn.stretch_mode = TextureButton.STRETCH_SCALE
	next_btn.focus_mode = Control.FOCUS_NONE
	if ResourceLoader.exists(NEXT_BTN_IMG):
		next_btn.texture_normal = load(NEXT_BTN_IMG)
	next_btn.custom_minimum_size = Vector2(next_w, next_h)
	next_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(next_btn)
	UiKit.add_press_bounce(next_btn)

	var next_lbl = Label.new()
	next_lbl.text = "LEVEL %d" % next_level
	next_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	next_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	next_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	next_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	next_lbl.add_theme_font_size_override("font_size", int(next_h * 0.42))
	next_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	next_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.15, 0.45, 1.0))
	next_lbl.add_theme_constant_override("outline_size", maxi(4, int(next_h * 0.08)))
	if font:
		next_lbl.add_theme_font_override("font", font)
	next_btn.add_child(next_lbl)

	next_btn.pressed.connect(func():
		if _done:
			return
		_done = true
		if NEXT_STARTS_LEVEL:
			GameData.goto_scene("res://scenes/GameScreen.tscn")
		else:
			GameData.goto_scene("res://scenes/MainMenu.tscn")
	)
