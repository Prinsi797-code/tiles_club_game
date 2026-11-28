extends Control

var card_refs: Array = []

func _ready():
	_build_ui()
	_fade_in()

func _fade_in():
	modulate.a = 0.0
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.25)

func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UiKit.add_screen_background(self, Color(0.35, 0.15, 0.55), "progress")

	var vw = size.x
	var vh = size.y

	# ---------- Header ----------
	var back_btn = UiKit.make_round_button("<", Vector2(20, UiKit.HEADER_TOP), 76, "res://images/tiles/back.png")
	back_btn.pressed.connect(func(): GameData.goto_scene("res://scenes/SettingsScreen.tscn"))
	add_child(back_btn)

	var title = Label.new()
	title.text = "EDIT TILESET"
	title.position = Vector2(0, UiKit.HEADER_TOP + 10)
	title.size = Vector2(vw, 50)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	title.add_theme_color_override("font_outline_color", Color(0.2, 0.3, 0.6))
	title.add_theme_constant_override("outline_size", 5)
	add_child(title)

	var scroll_top = UiKit.HEADER_TOP + 86
	var scroll = UiKit.make_centered_scroll(Vector2(0, scroll_top), Vector2(vw, vh - scroll_top))
	add_child(scroll)
	var center: CenterContainer = scroll.get_child(0)

	var list = VBoxContainer.new()
	list.custom_minimum_size = Vector2(min(680.0, vw - 40.0), 0)
	list.add_theme_constant_override("separation", 24)
	center.add_child(list)

	card_refs.clear()
	for ts in GameData.TILESETS:
		if ts["id"] == "custom":
			continue
		list.add_child(_make_tileset_card(ts))
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 24)
	list.add_child(spacer)


func _make_tileset_card(ts: Dictionary) -> Panel:
	var tileset_id = ts["id"]
	var is_selected = GameData.selected_tileset == tileset_id
	var is_ready = GameData.is_tileset_ready(tileset_id)

	var card = Panel.new()
	card.custom_minimum_size = Vector2(680, 200)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.65, 0.55) if is_selected else Color(0.55, 0.25, 0.75)
	sb.set_corner_radius_all(24)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(1, 1, 1, 0.35)
	card.add_theme_stylebox_override("panel", sb)

	# ---- 2x2 preview thumbnail ----
	var preview = Control.new()
	preview.position = Vector2(24, 30)
	preview.size = Vector2(140, 140)
	card.add_child(preview)

	var images = GameData.get_tileset_preview_sources(tileset_id, 4)
	var thumb_size = 64.0
	var gap = 8.0
	for i in range(min(4, images.size())):
		var col = i % 2
		var row = int(i / 2.0)
		var box = Panel.new()
		box.position = Vector2(col * (thumb_size + gap), row * (thumb_size + gap))
		box.size = Vector2(thumb_size, thumb_size)
		box.clip_contents = true
		if is_ready:
			var bsb = StyleBoxFlat.new()
			bsb.bg_color = Color(0, 0, 0, 0)
			bsb.set_corner_radius_all(12)
			box.add_theme_stylebox_override("panel", bsb)

			var icon = TextureRect.new()
			icon.set_anchors_preset(Control.PRESET_FULL_RECT)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			icon.clip_contents = true
			UiKit.load_image_source(icon, images[i])
			box.add_child(icon)
		else:
			var face_color = GameData.get_tileset_tile_bg(tileset_id)
			var bsb = StyleBoxFlat.new()
			bsb.bg_color = Color(face_color.r, face_color.g, face_color.b, 0.95)
			bsb.set_corner_radius_all(12)
			box.add_theme_stylebox_override("panel", bsb)
		preview.add_child(box)

	# ---- Name + status/select area ----
	var name_lbl = Label.new()
	name_lbl.text = ts["name"]
	name_lbl.position = Vector2(190, 40)
	name_lbl.size = Vector2(340, 60)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	name_lbl.add_theme_font_size_override("font_size", 22)
	name_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	card.add_child(name_lbl)

	if not is_ready:
		var soon_lbl = Label.new()
		soon_lbl.text = "COMING SOON"
		soon_lbl.position = Vector2(190, 110)
		soon_lbl.size = Vector2(340, 40)
		soon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		soon_lbl.add_theme_font_size_override("font_size", 18)
		soon_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
		card.add_child(soon_lbl)
	elif is_selected:
		var check = Panel.new()
		check.position = Vector2(24, 12)
		check.size = Vector2(36, 36)
		var csb = StyleBoxFlat.new()
		csb.bg_color = Color(0.1, 0.8, 0.5)
		csb.set_corner_radius_all(18)
		check.add_theme_stylebox_override("panel", csb)
		card.add_child(check)
		var check_lbl = Label.new()
		check_lbl.text = "V"
		check_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		check_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		check_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		check_lbl.add_theme_font_size_override("font_size", 20)
		check_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
		check.add_child(check_lbl)

		var selected_lbl = Label.new()
		selected_lbl.text = "SELECTED"
		selected_lbl.position = Vector2(190, 110)
		selected_lbl.size = Vector2(340, 40)
		selected_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		selected_lbl.add_theme_font_size_override("font_size", 16)
		selected_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
		card.add_child(selected_lbl)
	else:
		var select_btn = Button.new()
		select_btn.text = "SELECT"
		select_btn.position = Vector2(220, 110)
		select_btn.size = Vector2(200, 56)
		select_btn.focus_mode = Control.FOCUS_NONE
		select_btn.add_theme_font_size_override("font_size", 20)
		var bsb2 = StyleBoxFlat.new()
		bsb2.bg_color = UiKit.THEME_PANEL
		bsb2.set_corner_radius_all(18)
		bsb2.border_width_left = 2
		bsb2.border_width_top = 2
		bsb2.border_width_right = 2
		bsb2.border_width_bottom = 2
		bsb2.border_color = Color(1, 1, 1, 0.7)
		for state in ["normal", "hover", "pressed", "focus"]:
			select_btn.add_theme_stylebox_override(state, bsb2)
		select_btn.add_theme_color_override("font_color", Color(1, 1, 1))
		select_btn.pressed.connect(func(): _on_tileset_selected(tileset_id))
		card.add_child(select_btn)

	return card


func _on_tileset_selected(tileset_id: String):
	GameData.selected_tileset = tileset_id
	GameData.save_game()
	for child in get_children():
		child.queue_free()
	card_refs.clear()
	_build_ui()
