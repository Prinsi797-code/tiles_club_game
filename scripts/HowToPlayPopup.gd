class_name HowToPlayPopup
extends Control
# "HOW TO PLAY" popup - shown ONCE on the main screen after the app is installed.
# It auto-plays a mini game: the finger taps 3 same tiles one by one, they fly
# into the top tray box and get eliminated. Loops until the player taps OK / X.
#
# Put this file in res://scripts/  (class_name = HowToPlayPopup)
# Art used:  res://images/appopen/header.png  +  res://images/appopen/finger.png
#            res://images/backgrounds/close.png  +  res://images/backgrounds/level.png
#
# Usage:   HowToPlayPopup.open(self)                       # always show
#          if HowToPlayPopup.is_due(): HowToPlayPopup.open(self, on_closed_callable)

const TILE_SCENE = preload("res://scenes/Tile.tscn")

const HEADER_IMG := "res://images/appopen/header.png"
const FINGER_IMG := "res://images/appopen/finger.png"
const CLOSE_IMG := "res://images/backgrounds/close.png"
const OK_BG_IMG := "res://images/backgrounds/level.png"
const FONT_PATHS := [
	"res://fonts/Baloo_Bhai_2/static/BalooBhai2-Bold.ttf",
	"res://fonts/Baloo_Bhai_2/BalooBhai2-Bold.ttf",
]
const PREFS := "user://how_to_play.cfg"

# ---- testing: true = popup shows EVERY time the main menu opens ----
const ALWAYS_SHOW := false

# ---- look (all tunable) ----
const PANEL_BG := Color("#FBEBD1")
const PANEL_BORDER := Color("#FFF8EA")
const TRAY_BG := Color("#7D6C5C")
const TRAY_BORDER := Color("#5E4F42")
const SLOT_BG := Color("#F6EAD3")
const BOARD_BG := Color("#EED9B6")
const TEXT_COLOR := Color(1, 1, 1)
const TEXT_OUTLINE := Color("#3F5E2C")
const HEADER_W_FRAC := 0.85       # header.png width / panel width (kam = chhota header)
const TRAY_FILL := 1.1            # tile size inside tray slot (bigger = tile fills slot more)
const TILE_GAP := 4.0
const CLOSE_SIZE := 64.0          # close.png button size

# ---- demo ----
const COLS := 5
const ROWS := 3
const TRAY_SLOTS := 7
const DEMO_MATCHES := 3           # how many 3-tile matches the finger shows before the board resets
const FINGER_W := 96.0            # finger.png on-screen width
const FINGER_TIP := Vector2(0.30, 0.02)   # fingertip inside finger.png as fraction (x, y). Tune if the tip looks off
const PLAY_SOUNDS := true

const SYMBOL_CODES = ["CH", "LM", "WM", "TU", "BL"]
const SYMBOL_COLORS = [
	Color(0.85, 0.15, 0.25), Color(0.95, 0.8, 0.15), Color(0.25, 0.7, 0.35),
	Color(0.9, 0.35, 0.55), Color(0.85, 0.65, 0.1),
]

var _alive := true
var _closing := false
var _on_closed: Callable = Callable()
var _font: Font

var _panel: Panel
var _tile_layer: Control
var _finger: TextureRect
var _finger_shown := false

var _aspect := 1.0
var _tile_w := 0.0
var _tile_h := 0.0
var _slot_size := 0.0
var _tray_scale := 1.0
var _grid_origin := Vector2.ZERO
var _slot_centers: Array = []
var _grid: Array = []          # _grid[row][col] = tile
var _tray_tiles: Array = []


# ---------------------------------------------------------------
# Public API
# ---------------------------------------------------------------

static func is_due() -> bool:
	if ALWAYS_SHOW:
		return true
	var cf = ConfigFile.new()
	if cf.load(PREFS) != OK:
		return true
	return not bool(cf.get_value("tutorial", "seen", false))


static func open(parent: Node, on_closed: Callable = Callable()) -> HowToPlayPopup:
	var p := HowToPlayPopup.new()
	p._on_closed = on_closed
	parent.add_child(p)
	return p


func _mark_seen() -> void:
	var cf = ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("tutorial", "seen", true)
	cf.save(PREFS)


# ---------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------

func _ready() -> void:
	_mark_seen()   # counts as shown the moment it opens (install ke baad sirf 1 baar)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 4090
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = _load_font()
	_build()
	_run_demo.call_deferred()


func _exit_tree() -> void:
	_alive = false


func _load_font() -> Font:
	for p in FONT_PATHS:
		if ResourceLoader.exists(p):
			return load(p)
	return null


func _wait(sec: float) -> bool:
	if not _alive or not is_inside_tree():
		return false
	await get_tree().create_timer(sec).timeout
	return _alive and is_inside_tree()


# ---------------------------------------------------------------
# UI
# ---------------------------------------------------------------

func _compute_aspect() -> float:
	var images = GameData.get_active_tile_images()
	var urls = GameData.get_active_tile_image_urls()
	var total := 0.0
	var n := 0
	for i in range(COLS):
		var tex: Texture2D = null
		var url = str(urls[i]) if i < urls.size() else ""
		var path = str(images[i]) if i < images.size() else ""
		if url != "":
			tex = RemoteAssets.get_cached_texture(url)
		elif path != "" and ResourceLoader.exists(path):
			tex = load(path)
		if tex != null and tex.get_width() > 0:
			total += float(tex.get_height()) / float(tex.get_width())
			n += 1
	if n == 0:
		return 1.0
	return clampf(total / n, 0.8, 1.4)


func _flat(bg: Color, radius: int, border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.set_border_width_all(border_w)
		sb.border_color = border
	return sb


func _build() -> void:
	var vp = get_viewport_rect().size
	var vw = vp.x
	var vh = vp.y
	_aspect = _compute_aspect()

	# ---------- dim ----------
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# ---------- sizes ----------
	var pw = min(vw - 60.0, 640.0)
	var pad = 28.0
	var inner_w = pw - 2.0 * pad

	var header_tex: Texture2D = null
	if ResourceLoader.exists(HEADER_IMG):
		header_tex = load(HEADER_IMG)
	var header_w = pw * HEADER_W_FRAC
	var header_h = header_w * 0.415
	if header_tex != null and header_tex.get_width() > 0:
		header_h = header_w * float(header_tex.get_height()) / float(header_tex.get_width())
	var header_up = header_h * 0.55            # how far the header sticks out above the panel
	var top_gap = header_h * 0.45 + 16.0       # space under the header inside the panel

	var slot_gap = 6.0
	var tray_pad = 8.0
	_slot_size = floor((inner_w - 2.0 * tray_pad - (TRAY_SLOTS - 1) * slot_gap) / TRAY_SLOTS)
	var tray_h = _slot_size + 2.0 * tray_pad
	var tray_y = top_gap

	var board_pad = 14.0
	_tile_w = floor((inner_w - 2.0 * board_pad - (COLS - 1) * TILE_GAP) / COLS)
	_tile_h = floor(_tile_w * _aspect)
	var board_h = ROWS * _tile_h + (ROWS - 1) * TILE_GAP + 2.0 * board_pad
	var board_y = tray_y + tray_h + 22.0
	_grid_origin = Vector2(pad + board_pad, board_y + board_pad)

	var text_y = board_y + board_h + 14.0
	var text_h = 84.0
	var ok_w = 270.0
	var ok_h = ok_w * 512.0 / 1792.0           # level.png is 1792 x 512
	if ResourceLoader.exists(OK_BG_IMG):
		var ok_tex: Texture2D = load(OK_BG_IMG)
		if ok_tex != null and ok_tex.get_width() > 0:
			ok_h = ok_w * float(ok_tex.get_height()) / float(ok_tex.get_width())
	var ok_y = text_y + text_h + 8.0
	var panel_h = ok_y + ok_h + 30.0

	# fit on small screens
	var total_h = panel_h + header_up
	var fit = minf(1.0, (vh - 40.0) / total_h)
	var center_y = (panel_h - header_up) / 2.0

	# ---------- panel ----------
	_panel = Panel.new()
	_panel.size = Vector2(pw, panel_h)
	_panel.position = Vector2((vw - pw) / 2.0, vh / 2.0 - center_y)
	_panel.pivot_offset = Vector2(pw / 2.0, center_y)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _flat(PANEL_BG, 44, PANEL_BORDER, 5))
	add_child(_panel)

	var tray_bar = Panel.new()
	tray_bar.position = Vector2(pad, tray_y)
	tray_bar.size = Vector2(inner_w, tray_h)
	tray_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray_bar.add_theme_stylebox_override("panel", _flat(TRAY_BG, int(tray_h * 0.3), TRAY_BORDER, 3))
	_panel.add_child(tray_bar)

	_slot_centers.clear()
	for i in range(TRAY_SLOTS):
		var sx = pad + tray_pad + i * (_slot_size + slot_gap)
		var sy = tray_y + tray_pad
		var slot = Panel.new()
		slot.position = Vector2(sx, sy)
		slot.size = Vector2(_slot_size, _slot_size)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_theme_stylebox_override("panel", _flat(SLOT_BG, int(_slot_size * 0.18)))
		_panel.add_child(slot)
		_slot_centers.append(Vector2(sx + _slot_size / 2.0, sy + _slot_size / 2.0))

	# ---------- board background ----------
	var board_bg = Panel.new()
	board_bg.position = Vector2(pad, board_y)
	board_bg.size = Vector2(inner_w, board_h)
	board_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_bg.add_theme_stylebox_override("panel", _flat(BOARD_BG, 26))
	_panel.add_child(board_bg)

	_tile_layer = Control.new()
	_tile_layer.position = Vector2.ZERO
	_tile_layer.size = _panel.size
	_tile_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_tile_layer)

	var txt = Label.new()
	txt.text = "Collect 3 same tiles to eliminate"
	txt.position = Vector2(pad, text_y)
	txt.size = Vector2(inner_w, text_h)
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font:
		txt.add_theme_font_override("font", _font)
	txt.add_theme_font_size_override("font_size", 32)
	txt.add_theme_color_override("font_color", TEXT_COLOR)
	txt.add_theme_color_override("font_outline_color", TEXT_OUTLINE)
	txt.add_theme_constant_override("outline_size", 8)
	_panel.add_child(txt)

	var ok = Button.new()
	ok.text = "OK"
	ok.position = Vector2((pw - ok_w) / 2.0, ok_y)
	ok.size = Vector2(ok_w, ok_h)
	ok.focus_mode = Control.FOCUS_NONE
	var ok_sb: StyleBox
	if ResourceLoader.exists(OK_BG_IMG):
		var tsb = StyleBoxTexture.new()
		tsb.texture = load(OK_BG_IMG)
		ok_sb = tsb
	else:
		var fsb = _flat(Color("#7ACB32"), int(ok_h / 2.0), Color("#4C8A1B"), 5)
		fsb.border_width_bottom = 9
		ok_sb = fsb
	for state in ["normal", "hover", "pressed", "focus"]:
		ok.add_theme_stylebox_override(state, ok_sb)
	if _font:
		ok.add_theme_font_override("font", _font)
	ok.add_theme_font_size_override("font_size", 44)
	ok.add_theme_color_override("font_color", Color(1, 1, 1))
	ok.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	ok.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	ok.add_theme_color_override("font_outline_color", TEXT_OUTLINE)
	ok.add_theme_constant_override("outline_size", 10)
	ok.pressed.connect(_close)
	_panel.add_child(ok)

	# ---------- header.png (HOW TO PLAY) ----------
	if header_tex != null:
		var header = TextureRect.new()
		header.texture = header_tex
		header.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		header.stretch_mode = TextureRect.STRETCH_SCALE
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.size = Vector2(header_w, header_h)
		header.position = Vector2((pw - header_w) / 2.0, -header_up)
		_panel.add_child(header)

	var x_sz = CLOSE_SIZE
	var x_btn = Button.new()
	x_btn.size = Vector2(x_sz, x_sz)
	x_btn.position = Vector2(pw - x_sz * 0.6, -header_up * 0.2)
	x_btn.focus_mode = Control.FOCUS_NONE
	if ResourceLoader.exists(CLOSE_IMG):
		var empty = StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus"]:
			x_btn.add_theme_stylebox_override(state, empty)
		var x_img = TextureRect.new()
		x_img.texture = load(CLOSE_IMG)
		x_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		x_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		x_img.set_anchors_preset(Control.PRESET_FULL_RECT)
		x_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		x_btn.add_child(x_img)
	else:
		x_btn.text = "X"
		var x_sb = _flat(Color("#E8403B"), int(x_sz / 2.0), Color("#FFFFFF"), 4)
		for state in ["normal", "hover", "pressed", "focus"]:
			x_btn.add_theme_stylebox_override(state, x_sb)
		if _font:
			x_btn.add_theme_font_override("font", _font)
		x_btn.add_theme_font_size_override("font_size", 28)
		x_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	x_btn.pressed.connect(_close)
	_panel.add_child(x_btn)

	# ---------- finger (always on top) ----------
	if ResourceLoader.exists(FINGER_IMG):
		var f_tex: Texture2D = load(FINGER_IMG)
		var f_h = FINGER_W
		if f_tex != null and f_tex.get_width() > 0:
			f_h = FINGER_W * float(f_tex.get_height()) / float(f_tex.get_width())
		_finger = TextureRect.new()
		_finger.texture = f_tex
		_finger.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_finger.stretch_mode = TextureRect.STRETCH_SCALE
		_finger.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_finger.size = Vector2(FINGER_W, f_h)
		_finger.pivot_offset = Vector2(FINGER_W * FINGER_TIP.x, f_h * FINGER_TIP.y)
		_finger.z_index = 50
		_finger.modulate.a = 0.0
		_finger.position = Vector2(pw * 0.75, panel_h * 0.85) - _finger.pivot_offset
		_panel.add_child(_finger)

	# ---------- pop-in ----------
	_panel.scale = Vector2(fit * 0.8, fit * 0.8)
	modulate.a = 0.0
	var tw = create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.2)
	tw.tween_property(_panel, "scale", Vector2(fit, fit), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------
# Demo board
# ---------------------------------------------------------------

func _clear_board() -> void:
	for row in _grid:
		for t in row:
			if is_instance_valid(t):
				t.queue_free()
	_grid.clear()
	for t in _tray_tiles:
		if is_instance_valid(t):
			t.queue_free()
	_tray_tiles.clear()


func _spawn_board() -> void:
	_clear_board()
	var tile_bg = GameData.get_tileset_tile_bg(GameData.selected_tileset)
	var images = GameData.get_active_tile_images()
	var urls = GameData.get_active_tile_image_urls()
	for row in range(ROWS):
		var line: Array = []
		for col in range(COLS):
			var img = str(images[col]) if col < images.size() else ""
			var url = str(urls[col]) if col < urls.size() else ""
			var tile = TILE_SCENE.instantiate()
			tile.box_aspect = _aspect
			_tile_layer.add_child(tile)
			tile.setup(col, SYMBOL_CODES[col], SYMBOL_COLORS[col], 0, col, row, img, tile_bg, url)
			tile.set_tile_size(_tile_w)
			tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if tile.size.x < 1.0 or tile.size.y < 1.0:
				tile.size = Vector2(_tile_w, _tile_h)
			var cx = _grid_origin.x + col * (_tile_w + TILE_GAP) + _tile_w / 2.0
			var cy = _grid_origin.y + row * (_tile_h + TILE_GAP) + _tile_h / 2.0
			tile.position = Vector2(cx, cy) - tile.size / 2.0
			tile.pivot_offset = tile.size / 2.0
			tile.scale = Vector2.ZERO
			var tw = create_tween()
			tw.tween_property(tile, "scale", Vector2.ONE, 0.25).set_delay((row * COLS + col) * 0.02).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			line.append(tile)
			_tray_scale = (_slot_size - 8.0) / maxf(tile.size.x, tile.size.y) * TRAY_FILL
		_grid.append(line)
	_tray_count_reset()


func _tray_count_reset() -> void:
	_tray_tiles.clear()


# ---------------------------------------------------------------
# Auto-play
# ---------------------------------------------------------------

func _run_demo() -> void:
	if not await _wait(0.5):
		return
	while _alive:
		_spawn_board()
		if not await _wait(0.7):
			return
		for t in range(DEMO_MATCHES):
			# bottom tile first, like a real player
			for row in range(ROWS - 1, -1, -1):
				var tile = _grid[row][t]
				if not await _tap_tile(tile):
					return
			if not await _eliminate():
				return
		if not await _wait(0.8):
			return


func _move_finger(target: Vector2) -> bool:
	if _finger == null:
		return await _wait(0.3)
	var tip_now = _finger.position + _finger.pivot_offset
	var dist = tip_now.distance_to(target)
	var dur = clampf(dist / 900.0, 0.25, 0.6)
	var tw = create_tween().set_parallel(true)
	tw.tween_property(_finger, "position", target - _finger.pivot_offset, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not _finger_shown:
		_finger_shown = true
		tw.tween_property(_finger, "modulate:a", 1.0, 0.25)
	await tw.finished
	return _alive and is_inside_tree()


func _tap_tile(tile: Control) -> bool:
	if not is_instance_valid(tile):
		return false
	var target = tile.position + tile.size / 2.0 + Vector2(0, tile.size.y * 0.12)
	if not await _move_finger(target):
		return false

	var slot_c: Vector2 = _slot_centers[_tray_tiles.size()]
	_tray_tiles.append(tile)

	if _finger != null:
		var press = create_tween()
		press.tween_property(_finger, "scale", Vector2(0.82, 0.82), 0.08)
		press.tween_property(_finger, "scale", Vector2.ONE, 0.10)

	tile.z_index = 10
	var fly = create_tween().set_parallel(true)
	fly.tween_property(tile, "position", slot_c - tile.size / 2.0, 0.32).set_delay(0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fly.tween_property(tile, "scale", Vector2(_tray_scale, _tray_scale), 0.32).set_delay(0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await fly.finished
	if not _alive or not is_inside_tree():
		return false
	if PLAY_SOUNDS:
		SoundManager.play_block()
	return await _wait(0.12)


func _eliminate() -> bool:
	if not await _wait(0.15):
		return false
	if PLAY_SOUNDS:
		SoundManager.play_success()
	var last_tw: Tween = null
	for tile in _tray_tiles:
		if not is_instance_valid(tile):
			continue
		var s = _tray_scale
		var tw = create_tween()
		tw.tween_property(tile, "scale", Vector2(s * 1.2, s * 1.2), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(tile, "scale", Vector2.ZERO, 0.2).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(tile, "modulate:a", 0.0, 0.2)
		last_tw = tw
	if last_tw != null:
		await last_tw.finished
	if not _alive or not is_inside_tree():
		return false
	for tile in _tray_tiles:
		if is_instance_valid(tile):
			tile.queue_free()
	_tray_tiles.clear()
	if PLAY_SOUNDS:
		SoundManager.stop_success()
	return await _wait(0.3)

func _close() -> void:
	if _closing:
		return
	_closing = true
	_alive = false
	var tw = create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.2)
	await tw.finished
	if _on_closed.is_valid():
		_on_closed.call()
	queue_free()
