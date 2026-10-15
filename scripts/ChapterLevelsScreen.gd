extends Control

const COLS = 2
const CARD_W = 300
const CARD_H = 300
const PREVIEW_SIZE = 190
const IMG_UNLOCKED = "res://images/backgrounds/bg.png"      # green card
const IMG_LOCKED = "res://images/backgrounds/lock.png"      # grey lock card

func _ready():
	_build_ui()
	_fade_in()

func _fade_in():
	modulate.a = 0.0
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.25)

func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var vw = size.x
	var vh = size.y

	var world_idx = GameData.selected_world_idx
	var chapter_idx = GameData.selected_chapter_idx
	var w = GameData.WORLDS[world_idx]
	var r = GameData.get_chapter_range(world_idx, chapter_idx)

	var bg_color: Color = w["color"]
	UiKit.add_screen_background(self, Color(bg_color.r * 0.7, bg_color.g * 0.7, bg_color.b * 0.7, 1.0), "progress")

	var back_btn = UiKit.make_plate_button("<", Vector2(20, UiKit.HEADER_TOP), UiKit.HEADER_BTN_SZ, "res://images/tiles/back.png", UiKit.PLATE_ICON_FRAC)
	back_btn.pressed.connect(func(): GameData.goto_scene("res://scenes/ChaptersScreen.tscn"))
	add_child(back_btn)

	var name_lbl = Label.new()
	name_lbl.text = w["name"]
	name_lbl.position = Vector2(0, UiKit.HEADER_TOP + 18)
	name_lbl.size = Vector2(vw, 40)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 26)
	name_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	name_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
	name_lbl.add_theme_constant_override("outline_size", 4)
	add_child(name_lbl)

	var range_lbl = Label.new()
	range_lbl.text = "Levels %d - %d" % [r.x, r.y]
	range_lbl.position = Vector2(0, UiKit.HEADER_TOP + 60)
	range_lbl.size = Vector2(vw, 30)
	range_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	range_lbl.add_theme_font_size_override("font_size", 17)
	range_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	add_child(range_lbl)

	# ---------- Scrollable level grid ----------
	var scroll_top = UiKit.HEADER_TOP + 118
	var scroll = UiKit.make_centered_scroll(Vector2(0, scroll_top), Vector2(vw, vh - scroll_top))
	add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)

	var grid = GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	center.add_child(grid)

	for lvl in range(r.x, r.y + 1):
		grid.add_child(_make_level_card(lvl))


func _make_level_card(lvl: int) -> Control:
	var unlocked = GameData.is_level_unlocked(lvl)
	var is_current = unlocked and lvl == GameData.max_level

	var card = Button.new()
	card.custom_minimum_size = Vector2(CARD_W, CARD_H)
	card.text = ""
	card.focus_mode = Control.FOCUS_NONE
	card.disabled = not unlocked
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var empty = StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		card.add_theme_stylebox_override(state, empty)

	var img_path = IMG_UNLOCKED if unlocked else IMG_LOCKED
	if ResourceLoader.exists(img_path):
		var img = TextureRect.new()
		img.set_anchors_preset(Control.PRESET_FULL_RECT)
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_SCALE
		img.texture = load(img_path)
		card.add_child(img)
	else:
		var fb = Panel.new()
		fb.set_anchors_preset(Control.PRESET_FULL_RECT)
		fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fsb = StyleBoxFlat.new()
		fsb.bg_color = Color(0.55, 0.78, 0.25) if unlocked else Color(0.86, 0.9, 0.96)
		fsb.set_corner_radius_all(28)
		fb.add_theme_stylebox_override("panel", fsb)
		card.add_child(fb)

	if unlocked:
		var title = Label.new()
		title.text = "LEVEL " + str(lvl)
		title.position = Vector2(0, 18)
		title.size = Vector2(CARD_W, 32)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_font_size_override("font_size", 21)
		title.add_theme_color_override("font_color", Color(1, 1, 1))
		title.add_theme_color_override("font_outline_color", Color(0.1, 0.35, 0.05, 0.9))
		title.add_theme_constant_override("outline_size", 4)
		card.add_child(title)

		var preview = _make_shape_preview(lvl)
		preview.position = Vector2((CARD_W - PREVIEW_SIZE) / 2.0, 62)
		card.add_child(preview)
	if is_current:
		var badge_bg = Panel.new()
		badge_bg.position = Vector2(CARD_W - 96, 12)
		badge_bg.size = Vector2(84, 26)
		var bsb = StyleBoxFlat.new()
		bsb.bg_color = Color(1, 0.85, 0.2)
		bsb.set_corner_radius_all(13)
		badge_bg.add_theme_stylebox_override("panel", bsb)
		badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(badge_bg)

		var current_lbl = Label.new()
		current_lbl.text = "CURRENT"
		current_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		current_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		current_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		current_lbl.add_theme_font_size_override("font_size", 12)
		current_lbl.add_theme_color_override("font_color", Color(0.15, 0.12, 0.05))
		current_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_bg.add_child(current_lbl)

	if unlocked:
		card.pressed.connect(func():
			GameData.level = lvl
			GameData.goto_scene("res://scenes/GameScreen.tscn")
		)
	return card

func _make_shape_preview(lvl: int) -> Control:
	var box = Control.new()
	box.custom_minimum_size = Vector2(PREVIEW_SIZE, PREVIEW_SIZE)
	box.size = Vector2(PREVIEW_SIZE, PREVIEW_SIZE)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var layout = GameData.get_level_layout(lvl)
	var size = layout["grid_size"]
	var shape_id = layout["shape_id"]

	var cell = PREVIEW_SIZE / float(size)
	var block = cell * 0.8

	for row in range(size):
		for col in range(size):
			if GameData.shape_contains(shape_id, size, col, row):
				var sq = Panel.new()
				sq.position = Vector2(col * cell + (cell - block) / 2.0, row * cell + (cell - block) / 2.0)
				sq.size = Vector2(block, block)
				sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var sqsb = StyleBoxFlat.new()
				sqsb.bg_color = Color(1, 1, 1, 0.95)
				sqsb.set_corner_radius_all(int(block * 0.28))
				sqsb.border_width_left = 1
				sqsb.border_width_top = 1 
				sqsb.border_width_right = 1
				sqsb.border_width_bottom = 1
				sqsb.border_color = Color(0.6, 0.65, 0.8, 0.6)
				sq.add_theme_stylebox_override("panel", sqsb)
				box.add_child(sq)
	return box
