extends Control

const ON_COLOR = Color(0.3, 0.85, 0.45)
const OFF_COLOR = Color(0.25, 0.28, 0.4)
const KNOB_COLOR = Color(1, 1, 1)

func _ready():
	_build_ui()
	_fade_in()

func _fade_in():
	modulate.a = 0.0
	var t = create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.25)


func _build_ui():
	set_anchors_preset(Control.PRESET_FULL_RECT)

	UiKit.add_screen_background(self, Color(0.55, 0.35, 0.85), "progress")
	var vw = size.x

	var back_btn = UiKit.make_round_button("<", Vector2(20, UiKit.HEADER_TOP), 76, "res://images/tiles/back.png")
	back_btn.pressed.connect(func(): GameData.goto_scene("res://scenes/MainMenu.tscn"))
	add_child(back_btn)

	var theme_btn = UiKit.make_round_button("🎨", Vector2(vw - 20 - 76, UiKit.HEADER_TOP), 76)
	theme_btn.pressed.connect(func(): ThemePopup.open(self))
	add_child(theme_btn)

	var title = Label.new()
	title.text = "SETTINGS"
	title.position = Vector2(0, UiKit.HEADER_TOP + 10)
	title.size = Vector2(vw, 50)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	title.add_theme_color_override("font_outline_color", Color(0.2, 0.3, 0.6))
	title.add_theme_constant_override("outline_size", 5)
	add_child(title)

	# ---------- Toggle rows ----------
	var row_y = UiKit.HEADER_TOP + 156
	var row_spacing = 130

	_make_toggle_row("Music", GameData.music_on, row_y, func(v):
		SoundManager.set_music_enabled(v)
	)
	row_y += row_spacing

	_make_toggle_row("Sound Effects", GameData.sfx_on, row_y, func(v):
		SoundManager.set_sfx_enabled(v)
	)
	row_y += row_spacing

	_make_toggle_row("Vibration", GameData.vibration_on, row_y, func(v):
		GameData.vibration_on = v
		GameData.save_game()
		if v:
			SoundManager.vibrate(40)
	)
	row_y += row_spacing

	# ---------- Edit Tileset ----------
	var tileset_btn = Button.new()
	tileset_btn.text = "EDIT TILESET"
	tileset_btn.position = Vector2((vw - 640) / 2.0, row_y)
	tileset_btn.size = Vector2(640, 96)
	tileset_btn.focus_mode = Control.FOCUS_NONE
	tileset_btn.add_theme_font_size_override("font_size", 24)
	var tsb = StyleBoxFlat.new()
	tsb.bg_color = UiKit.THEME_PANEL
	tsb.set_corner_radius_all(20)
	tsb.border_width_left = 2
	tsb.border_width_top = 2
	tsb.border_width_right = 2
	tsb.border_width_bottom = 2
	tsb.border_color = Color(1, 1, 1, 0.5)
	for state in ["normal", "hover", "pressed", "focus"]:
		tileset_btn.add_theme_stylebox_override(state, tsb)
	tileset_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	tileset_btn.pressed.connect(func(): GameData.goto_scene("res://scenes/EditTilesetScreen.tscn"))
	add_child(tileset_btn)


func _make_toggle_row(label_text: String, initial_value: bool, y: float, on_change: Callable):
	var row_panel = Panel.new()
	row_panel.position = Vector2((size.x - 640) / 2.0, y)
	row_panel.size = Vector2(640, 96)
	var rsb = StyleBoxFlat.new()
	rsb.bg_color = Color(1, 1, 1, 0.12)
	rsb.set_corner_radius_all(20)
	rsb.border_width_left = 2
	rsb.border_width_top = 2
	rsb.border_width_right = 2
	rsb.border_width_bottom = 2
	rsb.border_color = Color(1, 1, 1, 0.35)
	row_panel.add_theme_stylebox_override("panel", rsb)
	add_child(row_panel)

	var lbl = Label.new()
	lbl.text = label_text
	lbl.position = Vector2(30, 0)
	lbl.size = Vector2(400, 96)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	row_panel.add_child(lbl)

	var toggle_track_size = Vector2(96, 52)
	var toggle_btn = Button.new()
	toggle_btn.flat = true
	toggle_btn.position = Vector2(640 - 30 - toggle_track_size.x, (96 - toggle_track_size.y) / 2.0)
	toggle_btn.size = toggle_track_size
	toggle_btn.focus_mode = Control.FOCUS_NONE
	var track_sb_on = StyleBoxFlat.new()
	track_sb_on.bg_color = ON_COLOR
	track_sb_on.set_corner_radius_all(int(toggle_track_size.y / 2))
	var track_sb_off = track_sb_on.duplicate()
	track_sb_off.bg_color = OFF_COLOR
	for state in ["normal", "hover", "pressed", "focus"]:
		toggle_btn.add_theme_stylebox_override(state, track_sb_on if initial_value else track_sb_off)
	row_panel.add_child(toggle_btn)

	var knob_size = 40.0
	var knob = Panel.new()
	knob.size = Vector2(knob_size, knob_size)
	knob.position = Vector2(6 if not initial_value else toggle_track_size.x - knob_size - 6, (toggle_track_size.y - knob_size) / 2.0)
	var ksb = StyleBoxFlat.new()
	ksb.bg_color = KNOB_COLOR
	ksb.set_corner_radius_all(int(knob_size / 2))
	knob.add_theme_stylebox_override("panel", ksb)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toggle_btn.add_child(knob)

	var is_on = initial_value
	toggle_btn.pressed.connect(func():
		is_on = not is_on
		for state in ["normal", "hover", "pressed", "focus"]:
			toggle_btn.add_theme_stylebox_override(state, track_sb_on if is_on else track_sb_off)
		var target_x = toggle_track_size.x - knob_size - 6 if is_on else 6.0
		var t = create_tween()
		t.tween_property(knob, "position:x", target_x, 0.15).set_trans(Tween.TRANS_SINE)
		on_change.call(is_on)
	)
