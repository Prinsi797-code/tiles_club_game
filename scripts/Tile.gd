class_name Tile
extends Button
# A single fruit tile: handles its own visuals + all animations
# (spawn, fly-to-tray, match-and-fall, shuffle-flip, shake, hint glow).

signal tapped(tile)

# Android phones (especially mid/low range Mali/Adreno GPUs) choke on the
# heavy shatter + 25-tap blur that iOS handles easily, so on Android we
# switch to lighter versions. iOS / desktop keep the original full-quality
# look - none of the iOS code paths were changed.
static var LOW_END: bool = OS.get_name() == "Android"
# Shatter grid on Android (3 = 3x3 chunky pieces). Raise to 4 for a prettier
# effect, lower is faster.
const LOW_END_SHATTER_GRID := 3
# Shatter grid on iOS / desktop (6 = 6x6 pieces per tile). Smaller number = bigger pieces.
const MATCH_GRID := 6
# How big the flying pieces are drawn (1.0 = exact cut size, 1.6 = noticeably bigger).
const SHARD_SCALE := 2.0
# Soft shadow under each flying piece (alpha 0 = no shadow).
const SHARD_SHADOW_ALPHA := 0.35
# Colour of the flying pieces: white face + dark brown thick edge at the bottom.
const SHARD_FACE_COLOR := Color("FBF8F3")
const SHARD_SIDE_COLOR := Color("362700")
# true = pieces show the tile's own picture, false = plain white pieces.
const SHARD_USE_ART := false

# ---- Hint glow (magic button: tiles chamkti hain tray me jaane se pehle) ----
const HINT_GLOW_COLOR := Color(0.35, 0.8, 1.0, 0.95)   # glow / shadow ka rang
const HINT_GLOW_FILL := Color(0.6, 0.9, 1.0, 0.35)     # tile ke peeche halka fill
const HINT_GLOW_SPREAD := 0.22                         # glow kitna door tak phailega (tile width ka hissa)

var tile_type: int = 0
var code: String = ""
var tile_color: Color = Color.WHITE
# Background colour of the tile's face itself (behind the icon).
# Plain white by default, but themed tilesets (e.g. Mahjong) can use a
# different tone here - see GameData.get_tileset_tile_bg.
var face_bg_color: Color = Color.WHITE
var icon_path: String = ""
# Remote tile art URL (from the /api/tiles Theme tilesets). When set,
# this takes priority over icon_path - see _refresh_icon_visual.
var icon_url: String = ""
var layer: int = 0
var grid_col: float = 0.0
var grid_row: float = 0.0
var locked: bool = false
var in_tray: bool = false
var original_position: Vector2 = Vector2.ZERO
# Height / width of the tile BOX. GameScreen sets one value for the whole
# board (average of the tileset's images), so every tile is the same size
# and each image is fitted INSIDE the box without any cropping.
# 0 = old behaviour (derive from this tile's own image).
var box_aspect: float = 0.0

var label: Label
var icon_panel: Panel
var icon_texture: TextureRect
var lock_overlay: ColorRect

var hint_glow: Panel
var _hint_glow_tween: Tween


func _ready():
	custom_minimum_size = Vector2(70, 70)
	size = Vector2(70, 70)
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_refresh_face_style()

	icon_panel = Panel.new()
	icon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_panel.position = Vector2(9, 9)
	icon_panel.size = Vector2(52, 52)
	var isb = StyleBoxFlat.new()
	isb.bg_color = tile_color
	isb.set_corner_radius_all(10)
	icon_panel.add_theme_stylebox_override("panel", isb)
	add_child(icon_panel)

	label = Label.new()
	label.text = code
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)

	lock_overlay = ColorRect.new()
	lock_overlay.color = Color(0, 0, 0, 0.35)
	lock_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	lock_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_overlay.visible = false
	add_child(lock_overlay)

	pressed.connect(_on_pressed)
	pivot_offset = size / 2


# Resizes the whole tile (button + icon box + icon image) to `new_size`
# while keeping the same internal proportions the tile was designed
# with at 70px, so board tiles can be made bigger/smaller (e.g. to use
# up spare left/right screen space) without redoing every offset.
func set_tile_size(new_size: float):
	# new_size is the tile WIDTH. Height follows the artwork's aspect
	# ratio when the image is taller than wide (e.g. candy tiles are
	# 152x177), so the bottom border isn't cropped off by the old
	# square "cover" fit. Square/wide art keeps the square tile.
	var new_h = new_size * _tile_aspect()
	custom_minimum_size = Vector2(new_size, new_h)
	size = Vector2(new_size, new_h)
	pivot_offset = size / 2

	if icon_panel:
		var inset = new_size * (9.0 / 70.0)
		var isz = new_size * (52.0 / 70.0)
		icon_panel.position = Vector2(inset, inset)
		icon_panel.size = Vector2(isz, isz)

	if icon_texture:
		_position_icon_texture(new_size)

	if hint_glow:
		_update_hint_glow_style()


func _tile_aspect() -> float:
	return box_aspect if box_aspect > 0.0 else _icon_aspect()


# Smoothly resize the tile (board size <-> tray size). Keeps the aspect.
func play_resize(target_w: float, duration: float = 0.24):
	if absf(size.x - target_w) < 0.5:
		set_tile_size(target_w)
		return
	var t = create_tween()
	t.tween_method(set_tile_size, size.x, target_w, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# Height / width of the current tile artwork, only when taller than
# wide (>1.0); otherwise 1.0 so the tile stays square.
func _icon_aspect() -> float:
	if icon_texture and icon_texture.texture:
		var tw = float(icon_texture.texture.get_width())
		var th = float(icon_texture.texture.get_height())
		if tw > 0.0 and th > tw:
			return th / tw
	return 1.0


func _has_icon_source() -> bool:
	return icon_url != "" or (icon_path != "" and ResourceLoader.exists(icon_path))


func _refresh_face_style():
	# A full custom tile image (e.g. the Mahjong tileset, where the
	# image already IS the whole tile artwork/border) should not sit
	# inside our own white rounded box - that just adds an unwanted
	# frame + shadow around it. So when an image is set, make the
	# button's own face fully transparent/borderless and let the image
	# fill the tile edge-to-edge instead (see _position_icon_texture).
	var sb = StyleBoxFlat.new()
	if _has_icon_source():
		sb.bg_color = Color(0, 0, 0, 0)
		sb.set_corner_radius_all(10)
		sb.shadow_size = 0
		sb.border_width_left = 0
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	else:
		sb.bg_color = face_bg_color
		sb.set_corner_radius_all(14)
		sb.shadow_size = 5
		sb.shadow_color = Color(0, 0, 0, 0.25)
		sb.border_width_left = 3
		sb.border_width_top = 3
		sb.border_width_right = 3
		sb.border_width_bottom = 3
		sb.border_color = Color(0.82, 0.84, 0.9)
	for state in ["normal", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(state, sb)

	var sb_disabled = sb.duplicate()
	if not _has_icon_source():
		sb_disabled.bg_color = face_bg_color
	add_theme_stylebox_override("disabled", sb_disabled)


func setup(p_type: int, p_code: String, p_color: Color, p_layer: int, p_col: float, p_row: float, p_icon_path: String = "", p_face_bg: Color = Color(1, 1, 1), p_icon_url: String = ""):
	tile_type = p_type
	code = p_code
	tile_color = p_color
	icon_path = p_icon_path
	icon_url = p_icon_url
	layer = p_layer
	grid_col = p_col
	grid_row = p_row
	face_bg_color = p_face_bg
	if label:
		label.text = code
	if icon_panel:
		var isb = StyleBoxFlat.new()
		isb.bg_color = tile_color
		isb.set_corner_radius_all(10)
		icon_panel.add_theme_stylebox_override("panel", isb)
	_refresh_face_style()
	_refresh_icon_visual()


func _refresh_icon_visual():
	if not _has_icon_source():
		if icon_texture:
			icon_texture.visible = false
		if icon_panel:
			icon_panel.visible = true
		if label:
			label.visible = true
		return

	if icon_texture == null:
		icon_texture = TextureRect.new()
		icon_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_texture.clip_contents = true
		add_child(icon_texture)
	_position_icon_texture(size.x)
	icon_texture.visible = true
	if icon_panel:
		icon_panel.visible = false
	if label:
		label.visible = false

	if icon_url != "":
		# Remote tileset art (Theme popup selection). Show a cached
		# copy instantly if we have one; otherwise keep the tile's
		# plain face showing (icon_texture stays without a texture,
		# which just renders nothing extra) until the download lands -
		# fine because _refresh_face_style already gave the tile a
		# transparent face for icon_url tiles, matching the final look.
		var cached = RemoteAssets.get_cached_texture(icon_url)
		if cached:
			icon_texture.texture = cached
			set_tile_size(size.x)
		else:
			var requested_url = icon_url
			RemoteAssets.get_texture(icon_url, func(tex):
				if tex and is_instance_valid(self) and icon_url == requested_url:
					icon_texture.texture = tex
					set_tile_size(size.x)
			)
	else:
		icon_texture.texture = load(icon_path)
		set_tile_size(size.x)


# A tileset icon can be either a small centered glyph on a plain card
# (e.g. the fruit tileset) or a full ready-made tile graphic that
# already includes its own border/background art (e.g. the Mahjong
# tileset). We can't tell those apart from the path alone, so we
# always fill the tile edge-to-edge with "cover" scaling - for a
# glyph-style image this still looks correct since those source PNGs
# are already square with transparent padding baked in, and for a
# full tile image it removes the double-border look the old inset+box
# style produced.
func _position_icon_texture(new_size: float):
	if not icon_texture:
		return
	var aspect = _tile_aspect()
	icon_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# Taller-than-wide art is stretched to the (taller) tile box, whose
	# ratio matches the image, so nothing is cropped. Otherwise keep the
	# original edge-to-edge "cover" behaviour.
	if box_aspect > 0.0:
		# Whole image always visible: fitted inside the box, never cropped.
		icon_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	else:
		icon_texture.stretch_mode = TextureRect.STRETCH_SCALE if aspect > 1.0 else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon_texture.position = Vector2.ZERO
	icon_texture.size = Vector2(new_size, new_size * aspect)
	icon_texture.custom_minimum_size = Vector2(new_size, new_size * aspect)
	_apply_lock_visual()


# Covered (locked) tiles get a soft blur + darker tint on their artwork so
# the player can see at a glance that another tile is sitting on top.
# The blur happens in a tiny canvas_item shader on the icon TextureRect,
# so it is cheap (no screen-texture copy) even with 100+ tiles on screen.
const LOCK_BLUR := 0.012     # blur radius as a fraction of the image size; bigger = blurrier
const LOCK_DARKEN := 0.70    # 1.0 = no darkening, lower = darker
static var _lock_material: ShaderMaterial = null
static var _lock_material_lite: ShaderMaterial = null


# Android version: 5 samples instead of 25 (centre + 4 diagonals). No mipmaps
# needed, so it is safe for every texture (res:// and remote downloads).
static func _get_lock_material_lite() -> ShaderMaterial:
	if _lock_material_lite == null:
		var sh := Shader.new()
		sh.code = """
shader_type canvas_item;
uniform float blur = 0.012;
uniform float darken = 0.70;
void fragment() {
	vec2 o = vec2(blur * 0.75);
	vec4 c0 = texture(TEXTURE, UV);
	vec4 c1 = texture(TEXTURE, UV + vec2( o.x,  o.y));
	vec4 c2 = texture(TEXTURE, UV + vec2(-o.x,  o.y));
	vec4 c3 = texture(TEXTURE, UV + vec2( o.x, -o.y));
	vec4 c4 = texture(TEXTURE, UV + vec2(-o.x, -o.y));
	vec4 sum = vec4(c0.rgb * c0.a, c0.a) * 2.0
		+ vec4(c1.rgb * c1.a, c1.a)
		+ vec4(c2.rgb * c2.a, c2.a)
		+ vec4(c3.rgb * c3.a, c3.a)
		+ vec4(c4.rgb * c4.a, c4.a);
	sum /= 6.0;
	vec3 rgb = sum.a > 0.0001 ? sum.rgb / sum.a : vec3(0.0);
	float g = dot(rgb, vec3(0.299, 0.587, 0.114));
	rgb = mix(rgb, vec3(g), 0.25) * darken;
	COLOR = vec4(rgb, sum.a) * COLOR;
}
"""
		_lock_material_lite = ShaderMaterial.new()
		_lock_material_lite.shader = sh
		_lock_material_lite.set_shader_parameter("blur", LOCK_BLUR)
		_lock_material_lite.set_shader_parameter("darken", LOCK_DARKEN)
	return _lock_material_lite


static func _get_lock_material() -> ShaderMaterial:
	if LOW_END:
		return _get_lock_material_lite()
	if _lock_material == null:
		var sh := Shader.new()
		sh.code = """
shader_type canvas_item;
uniform float blur = 0.012;
uniform float darken = 0.70;
void fragment() {
	vec4 sum = vec4(0.0);
	float wsum = 0.0;
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			vec2 o = vec2(float(x), float(y)) * 0.5 * blur;
			float w = 1.0 / (1.0 + float(x * x + y * y));
			vec4 c = texture(TEXTURE, UV + o);
			sum += vec4(c.rgb * c.a, c.a) * w;
			wsum += w;
		}
	}
	sum /= wsum;
	vec3 rgb = sum.a > 0.0001 ? sum.rgb / sum.a : vec3(0.0);
	float g = dot(rgb, vec3(0.299, 0.587, 0.114));
	rgb = mix(rgb, vec3(g), 0.25) * darken;
	COLOR = vec4(rgb, sum.a) * COLOR;
}
"""
		_lock_material = ShaderMaterial.new()
		_lock_material.shader = sh
		_lock_material.set_shader_parameter("blur", LOCK_BLUR)
		_lock_material.set_shader_parameter("darken", LOCK_DARKEN)
	return _lock_material


func _apply_lock_visual():
	var has_tex = icon_texture != null and icon_texture.visible
	if icon_texture:
		icon_texture.material = _get_lock_material() if (locked and has_tex) else null
	# The flat dark overlay is only needed when there is no artwork to blur.
	if lock_overlay:
		lock_overlay.visible = locked and not has_tex


func set_locked(v: bool):
	locked = v
	_apply_lock_visual()
	# Deliberately NOT setting `disabled = v` here. A disabled Button in
	# Godot swallows clicks entirely (no "pressed" signal at all), so a
	# covered tile would just sit there doing nothing when tapped - no
	# feedback that it was even touched. We want the opposite: tapping a
	# covered tile should still register and shake in place (see
	# _on_pressed below) to tell the player "this one's blocked", so the
	# button stays enabled and `locked` alone gates whether it can
	# actually be picked into the tray.
	disabled = false


func _on_pressed():
	if in_tray:
		return
	if locked:
		# Covered by another tile above it - can't be picked yet. Give a
		# quick shake + a light haptic buzz so the tap clearly "landed"
		# instead of silently doing nothing, instead of it looking dead.
		play_shake()
		SoundManager.vibrate(15)
		return
	tapped.emit(self)


func play_spawn(delay: float = 0.0):
	scale = Vector2.ZERO
	var t = create_tween()
	t.tween_interval(delay)
	t.tween_property(self, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func play_move_to(target_pos: Vector2, duration: float = 0.35, on_done = null):
	var t = create_tween()
	t.set_parallel(true)
	t.tween_property(self, "position", target_pos, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.set_parallel(false)
	t.tween_property(self, "scale", Vector2(1.18, 1.18), duration * 0.45).set_trans(Tween.TRANS_SINE)
	t.tween_property(self, "scale", Vector2.ONE, duration * 0.35)
	if on_done != null:
		t.finished.connect(on_done)


# A quick "recognized" bounce played the instant a match of 3 is
# detected, BEFORE the shatter starts - gives the 3rd tile a beat to
# visibly settle into the tray instead of jumping straight into the
# break animation the moment it lands.
func play_match_pulse():
	var t = create_tween()
	t.tween_property(self, "scale", Vector2(1.2, 1.2), 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


# Match duration constants, shared with GameScreen so its win/compact
# timers can wait for this animation to actually finish.
const MATCH_BURST_DURATION := 0.16
const MATCH_ANIM_DURATION := 1.0


# One flying piece: the matching part of the tile's own artwork (texture + UV)
# with a thin thick "side" edge underneath so it looks like a real chunk.
func _make_shard(local_pts: PackedVector2Array, thick: float, art: Texture2D = null, uv_pts: PackedVector2Array = PackedVector2Array()) -> Node2D:
	var root = Node2D.new()

	# soft drop shadow (so the piece looks lifted off the screen)
	if SHARD_SHADOW_ALPHA > 0.0:
		var shadow = Polygon2D.new()
		shadow.polygon = _scale_poly(local_pts, 1.12)
		shadow.color = Color(0, 0, 0, SHARD_SHADOW_ALPHA)
		shadow.position = Vector2(thick * 0.8, thick + 5.0)
		root.add_child(shadow)

	# thick side edge (3D look)
	var side = Polygon2D.new()
	side.polygon = local_pts
	side.color = SHARD_SIDE_COLOR
	side.position = Vector2(0, thick)
	if not LOW_END:
		side.antialiased = true
	root.add_child(side)

	var face = Polygon2D.new()
	face.polygon = local_pts
	if art != null and uv_pts.size() == local_pts.size():
		# show the same part of the tile image that this piece was cut from
		face.texture = art
		face.uv = uv_pts
	else:
		face.color = SHARD_FACE_COLOR
	if not LOW_END:
		face.antialiased = true
	root.add_child(face)
	return root


func _scale_poly(pts: PackedVector2Array, k: float) -> PackedVector2Array:
	var out = PackedVector2Array()
	for p in pts:
		out.append(p * k)
	return out


# Cuts every corner of a convex polygon (4 corners -> 8 points) so the piece
# looks like a chunky, rounded chip instead of a sharp sliver.
func _chamfer(pts: PackedVector2Array, k: float) -> PackedVector2Array:
	var out = PackedVector2Array()
	var n = pts.size()
	for i in range(n):
		var prev = pts[(i - 1 + n) % n]
		var cur = pts[i]
		var nxt = pts[(i + 1) % n]
		out.append(cur.lerp(prev, k))
		out.append(cur.lerp(nxt, k))
	return out


func play_match_and_remove(on_done = null):
	var parent = get_parent()
	var base_pos = position
	var center = base_pos + size / 2.0

	# ---- how the artwork sits on the tile (so each piece shows the right part) ----
	var art_tex: Texture2D = null
	if SHARD_USE_ART and icon_texture != null and icon_texture.visible and icon_texture.texture != null:
		art_tex = icon_texture.texture
	var tw := 1.0
	var th := 1.0
	var map_scale := Vector2.ONE
	var map_off := Vector2.ZERO
	if art_tex != null:
		tw = maxf(float(art_tex.get_width()), 1.0)
		th = maxf(float(art_tex.get_height()), 1.0)
		if box_aspect > 0.0:
			# image is centred + fitted inside the box (no crop)
			var s = minf(size.x / tw, size.y / th)
			map_scale = Vector2(s, s)
			map_off = (size - Vector2(tw, th) * s) / 2.0
		else:
			map_scale = Vector2(size.x / tw, size.y / th)

	# ---- cut the tile with a jittered lattice ----
	var cols = LOW_END_SHATTER_GRID if LOW_END else MATCH_GRID
	var rows = cols
	var cw = size.x / cols
	var ch = size.y / rows
	var pts = []
	for r in range(rows + 1):
		var row_pts = []
		for c in range(cols + 1):
			var p = Vector2(c * cw, r * ch)
			if c > 0 and c < cols:
				p.x += randf_range(-cw * 0.25, cw * 0.25)
			if r > 0 and r < rows:
				p.y += randf_range(-ch * 0.25, ch * 0.25)
			row_pts.append(p)
		pts.append(row_pts)

	var shards = []
	for r in range(rows):
		for c in range(cols):
			var a = pts[r][c]
			var b = pts[r][c + 1]
			var d = pts[r + 1][c + 1]
			var e = pts[r + 1][c]
			# mostly chunky quads, some split into triangles
			if randf() < 0.12:
				if randf() < 0.5:
					shards.append([a, b, d])
					shards.append([a, d, e])
				else:
					shards.append([a, b, e])
					shards.append([b, d, e])
			else:
				shards.append([a, b, d, e])

	var fragments = []
	var thick = max(size.x * 0.06, 4.0)   # 3D thickness of each piece
	for poly_pts in shards:
		var centroid = Vector2.ZERO
		for p in poly_pts:
			centroid += p
		centroid /= poly_pts.size()

		var local_pts = PackedVector2Array()
		var uv_pts = PackedVector2Array()
		for p in poly_pts:
			local_pts.append(p - centroid)
			if art_tex != null:
				var uv = (p - map_off) / map_scale
				uv_pts.append(Vector2(clampf(uv.x, 0.0, tw), clampf(uv.y, 0.0, th)))

		if art_tex == null:
			local_pts = _chamfer(local_pts, 0.28)   # cut the corners -> chunky rounded piece
		var frag = _make_shard(local_pts, thick, art_tex, uv_pts)
		frag.position = base_pos + centroid
		frag.z_index = 4000
		if parent:
			parent.add_child(frag)
		fragments.append(frag)

	visible = false
	modulate.a = 0.0

	var burst_dur = MATCH_BURST_DURATION
	var dur = MATCH_ANIM_DURATION
	for frag in fragments:
		var t = create_tween()
		# pieces from the top of the tile start a little earlier -> one continuous
		# flow downwards instead of everything leaving in a single line
		var rel_y = clampf((frag.position.y - base_pos.y) / maxf(size.y, 1.0), 0.0, 1.0)
		var delay = rel_y * 0.10 + randf_range(0.0, 0.14)

		var dir = frag.position - center
		if dir.length() < 1.0:
			dir = Vector2(randf_range(-1, 1), randf_range(-1, 1))
		dir = dir.normalized()
		var burst_pos = frag.position + dir * randf_range(40, 130) + Vector2(0, -randf_range(10, 50))

		var rand_rot = randf_range(-540, 540)
		# mostly falls DOWN, with a modest sideways spread (slightly to the left)
		var drift_x = randf_range(-260, 140) + dir.x * 50.0
		var fall_dist = randf_range(900, 1500)

		# Fake 3D tumble: scale.x goes through 0 to a negative value = the piece
		# flips over while falling. Pieces stay big (SHARD_SCALE).
		var sgn = -1.0 if randf() < 0.5 else 1.0
		var end_scale = Vector2(sgn * randf_range(0.5, 1.0) * SHARD_SCALE, randf_range(0.85, 1.15) * SHARD_SCALE)

		t.tween_interval(delay)

		t.set_parallel(true)
		t.tween_property(frag, "position", burst_pos, burst_dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(frag, "scale", Vector2.ONE * SHARD_SCALE * 1.15, burst_dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.chain()

		t.set_parallel(true)
		t.tween_property(frag, "position", burst_pos + Vector2(drift_x, fall_dist), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(frag, "rotation_degrees", rand_rot, dur).set_trans(Tween.TRANS_SINE)
		t.tween_property(frag, "scale", end_scale, dur).set_trans(Tween.TRANS_SINE)
		t.tween_property(frag, "modulate:a", 0.0, dur * 0.06).set_delay(dur * 0.94)

	get_tree().create_timer(burst_dur + dur + 0.15).timeout.connect(func():
		for frag in fragments:
			if is_instance_valid(frag):
				frag.queue_free()
		if on_done != null:
			on_done.call()
		if is_instance_valid(self):
			queue_free()
	)


func play_shuffle_flip(new_type: int, new_code: String, new_color: Color, new_icon_path: String = "", new_icon_url: String = ""):
	var t = create_tween()
	t.tween_property(self, "scale:x", 0.0, 0.14).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func():
		setup(new_type, new_code, new_color, layer, grid_col, grid_row, new_icon_path, face_bg_color, new_icon_url)
	)
	t.tween_property(self, "scale:x", 1.0, 0.14).set_trans(Tween.TRANS_SINE)


func play_shake():
	var t = create_tween()
	var base_x = position.x
	for i in range(4):
		t.tween_property(self, "position:x", base_x + (8 if i % 2 == 0 else -8), 0.05)
	t.tween_property(self, "position:x", base_x, 0.05)


# ---------------------------------------------------------------
# Hint glow: magic button dabane par jo tiles tray me jayengi,
# pehle unke peeche blue glow + shadow aata hai (halka pulse karta hai).
# ---------------------------------------------------------------
func show_hint_glow():
	if hint_glow == null:
		hint_glow = Panel.new()
		hint_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint_glow.show_behind_parent = true   # tile ke peeche draw hoga
		add_child(hint_glow)
		move_child(hint_glow, 0)
	_update_hint_glow_style()
	hint_glow.visible = true
	hint_glow.modulate.a = 0.0
	if _hint_glow_tween and _hint_glow_tween.is_valid():
		_hint_glow_tween.kill()
	_hint_glow_tween = create_tween().set_loops()
	_hint_glow_tween.tween_property(hint_glow, "modulate:a", 1.0, 0.35)
	_hint_glow_tween.tween_property(hint_glow, "modulate:a", 0.55, 0.35)


func hide_hint_glow():
	if _hint_glow_tween and _hint_glow_tween.is_valid():
		_hint_glow_tween.kill()
	_hint_glow_tween = null
	if hint_glow != null and is_instance_valid(hint_glow):
		hint_glow.queue_free()
	hint_glow = null


func _update_hint_glow_style():
	if hint_glow == null:
		return
	var sb = StyleBoxFlat.new()
	sb.bg_color = HINT_GLOW_FILL
	sb.set_corner_radius_all(int(size.x * 0.14))
	sb.shadow_color = HINT_GLOW_COLOR
	sb.shadow_size = int(size.x * HINT_GLOW_SPREAD)   # glow kitna door tak phailega
	hint_glow.add_theme_stylebox_override("panel", sb)
	hint_glow.position = Vector2.ZERO
	hint_glow.size = size
