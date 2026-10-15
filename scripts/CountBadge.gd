class_name CountBadge
extends RefCounted

const BADGE_IMG := "res://images/backgrounds/red.png"
const BADGE_SCALE := 0.38
const SHIFT_X := 0.0
const SHIFT_Y := 0.0

static func make(parent_btn: Control, count: int) -> Label:
	var bs: float = maxf(34.0, parent_btn.size.x * BADGE_SCALE)
	var badge := Control.new()
	badge.size = Vector2(bs, bs)
	badge.position = Vector2(
		parent_btn.size.x - bs + bs * SHIFT_X,
		-bs * 0.25 + bs * SHIFT_Y
	)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent_btn.add_child(badge)

	if ResourceLoader.exists(BADGE_IMG):
		var img := TextureRect.new()
		img.texture = load(BADGE_IMG)
		img.set_anchors_preset(Control.PRESET_FULL_RECT)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_SCALE
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(img)
	else:
		# Fallback if red.png is missing.
		var p := Panel.new()
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.9, 0.15, 0.2)
		sb.set_corner_radius_all(int(bs / 2.0))
		sb.set_border_width_all(2)
		sb.border_color = Color(1, 1, 1)
		p.add_theme_stylebox_override("panel", sb)
		badge.add_child(p)

	var lbl := Label.new()
	lbl.text = str(count)
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", int(bs * 0.52))
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	lbl.add_theme_color_override("font_outline_color", Color(0.45, 0.0, 0.05, 1.0))
	lbl.add_theme_constant_override("outline_size", maxi(2, int(bs * 0.1)))
	badge.add_child(lbl)
	return lbl
