class_name BlastBoard
extends Control
# "New Blast" mode: 5x8 grid of tiles of the selected tileset.
# Tap two identical tiles. If they can be joined by a line with at most
# 2 turns (through empty cells / outside the board), they blast.
# Clear the whole grid -> `cleared` signal (GameScreen shows level complete).

signal cleared
signal tutorial_done

const TILE_SCENE = preload("res://scenes/Tile.tscn")
const GAP := 4.0
const MAX_TILE_W := 200.0
const LINE_COLOR := Color(1.0, 0.9, 0.3)
const LINE_WIDTH := 8.0
const LINE_SHOW_SEC := 0.18
const SHOW_CONNECT_LINE := false   # true = yellow joining line wapas aa jayegi
const FINGER_IMG := "res://images/appopen/finger.png"
const TUT_SAVE := "user://blast_tutorial.cfg"
const TUT_START_DELAY := 0.9            # tiles pop-in ke baad finger aane ka delay
const FINGER_W_FRAC := 0.8              # finger width = tile width * ye
const FINGER_TIP := Vector2(0.35, 0.0)  # finger image ka "nok" kahan hai (0..1). Image ke hisaab se adjust karo
const FINGER_BOB := 14.0                # upar-neeche hilne ka distance

# --- select / reject animation ---
const SELECT_SCALE := 1.25     # tapped tile kitni zoom ho
const SELECT_SEC := 0.15
const REJECT_HOLD_SEC := 0.35  # jud na paye to dono tiles itni der zoom me rukti hain
const RETURN_SEC := 0.2        # wapas apni jagah / size me aane ka time

# --- collide blast timing (seconds) ---
const ZOOM_SEC := 0.15      # tiles zoom in place
const FLY_SEC := 0.28       # tiles fly to the board centre
const HIT_SEC := 0.10       # tiles slam into each other
const FADE_SEC := 0.12      # tiles vanish after the hit
# --- tile click: piche se nikalne wale chhote sparkles ---
const SPARK_DOTS := 8          # glow dots ki quantity (kam = aur halka)
const SPARK_CUBES := 5         # chhote rounded cubes ki quantity (0 = band)
const SPARK_LIFE := 0.6
const SPARK_SPEED_MIN := 40.0
const SPARK_SPEED_MAX := 130.0
const SPARK_DOT_SCALE := Vector2(0.35, 0.8)    # min, max
const SPARK_CUBE_SCALE := Vector2(0.18, 0.34)  # min, max
const RING_SIZE := 160.0       # glow ring ki base size
const RING_END_SCALE := 2.4    # kitni phailegi
const RING_ALPHA := 0.55       # kam = aur halki
const BLAST_TOTAL := ZOOM_SEC + FLY_SEC + HIT_SEC + FADE_SEC + 0.05
const ZOOM_SCALE := 1.3
const BURST_COLORS := [Color("#2BFF7A"), Color("#38D9FF"), Color("#FFE933"), Color("#FF8A1E"), Color("#FF6FA8")]

var _symbols: Array = []
var _aspect := 1.0
var _tiles: Array = []    # [row][col] -> Tile / true (placeholder) / null (empty)
var _types: Array = []    # [row][col] -> int
var _selected = null
var _sel_pos := Vector2i(-1, -1)
var _busy := false
var refill_enabled := true     # true = match ke baad naye tiles upar se aate hain
var frozen := false            # true = taps band (game over)
var _refill_queue: Array = []
var _owed: Array = []          # jin types ki ek tile aa chuki hai, jodidar baaki hai
const OWED_TARGET := 3         # itne types ka jodidar "baaki" rakhte hain (zyada = pairs aur door)
const FALL_SEC_PER_ROW := 0.07
const FALL_MIN_SEC := 0.16
var _remaining := 0
var _tw := 0.0
var _th := 0.0
var _ox := 0.0
var _oy := 0.0
var cols := 5
var rows := 8
var _mask: Array = []    # [row][col] -> bool (shape ke andar hai ya nahi)
var _cells: Array = []   # Vector2i(col, row) list
var _tut_active := false
var _tut_step := 0
var _tut_a := Vector2i(-1, -1)
var _tut_b := Vector2i(-1, -1)
var _finger: TextureRect = null
var _finger_tw: Tween = null
const TUT_ROUNDS := 2        # kitni baar finger dikhana hai
var _tut_round := 0
var _tut_pending := false    # blast ke baad agla round shuru karna hai

func setup(symbols: Array, aspect: float, layout: Dictionary = {}) -> void:
	_symbols = symbols
	_aspect = aspect
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	cols = int(layout.get("cols", 5))
	rows = int(layout.get("rows", 8))
	_cells = layout.get("cells", []).duplicate()
	if _cells.is_empty():
		for r in range(rows):
			for c in range(cols):
				_cells.append(Vector2i(c, r))

	_mask.clear()
	for r in range(rows):
		var line: Array = []
		line.resize(cols)
		line.fill(false)
		_mask.append(line)
	for v in _cells:
		_mask[v.y][v.x] = true

	_tw = minf((size.x - GAP * (cols - 1)) / cols, (size.y - GAP * (rows - 1)) / (rows * _aspect))
	_tw = minf(_tw, MAX_TILE_W)
	_th = _tw * _aspect
	_ox = (size.x - (cols * _tw + (cols - 1) * GAP)) / 2.0
	_oy = maxf(0.0, (size.y - (rows * _th + (rows - 1) * GAP)) * 0.4)

	# pairs: shape ke cells / 2, available types me baant do
	var type_count := maxi(_symbols.size(), 1)
	var flat: Array = []
	for p in range(_cells.size() / 2):
		flat.append(p % type_count)
		flat.append(p % type_count)

	_tiles.clear()
	_types.clear()
	for r in range(rows):
		_tiles.append([])
		_types.append([])
		for c in range(cols):
			_tiles[r].append(true if _mask[r][c] else null)
			_types[r].append(0)

	for _attempt in range(100):
		flat.shuffle()
		for i in range(_cells.size()):
			var v: Vector2i = _cells[i]
			_types[v.y][v.x] = flat[i]
		if _has_move():
			break

	_remaining = _cells.size()
	for i in range(_cells.size()):
		var v: Vector2i = _cells[i]
		var tile = _make_tile(_types[v.y][v.x], v.y, v.x)
		tile.position = _cell_pos(v.y, v.x)
		_tiles[v.y][v.x] = tile
		tile.modulate.a = 0.0
		tile.create_tween().tween_property(tile, "modulate:a", 1.0, 0.2).set_delay(i * 0.015)
		
func _cell_pos(r: int, c: int) -> Vector2:
	return Vector2(_ox + c * (_tw + GAP), _oy + r * (_th + GAP))


func _cell_center(r: int, c: int) -> Vector2:
	return _cell_pos(r, c) + Vector2(_tw, _th) / 2.0

# ---------------------------------------------------------------
# First-time tutorial (finger)
# ---------------------------------------------------------------
func _tut_seen() -> bool:
	var cf := ConfigFile.new()
	if cf.load(TUT_SAVE) != OK:
		return false
	return bool(cf.get_value("blast", "seen", false))


func _tut_mark_seen() -> void:
	var cf := ConfigFile.new()
	cf.set_value("blast", "seen", true)
	cf.save(TUT_SAVE)


# true return kare to tutorial chalu hoga
func start_tutorial_if_needed() -> bool:
	if _tut_seen() or not ResourceLoader.exists(FINGER_IMG):
		return false
	if not _tut_find_pair():
		return false
	_tut_active = true
	_tut_step = 0
	_tut_begin()
	return true


func _tut_begin() -> void:
	await get_tree().create_timer(TUT_START_DELAY).timeout
	if not is_inside_tree() or not _tut_active:
		return
	_tut_point_at(_tut_a, false)

# Sabse chhota path wali same-type pair dhundho
func _tut_find_pair() -> bool:
	var best := 9999
	var cells: Array = []
	for r in range(rows):
		for c in range(cols):
			if _tiles[r][c] != null:
				cells.append(Vector2i(c, r))
	for i in range(cells.size()):
		for j in range(i + 1, cells.size()):
			var a: Vector2i = cells[i]
			var b: Vector2i = cells[j]
			if _types[a.y][a.x] != _types[b.y][b.x]:
				continue
			var path := _find_path(a, b)
			if not path.is_empty() and path.size() < best:
				best = path.size()
				_tut_a = a
				_tut_b = b
	return best < 9999

func _tut_point_at(rc: Vector2i, animate: bool) -> void:
	if _finger == null:
		var tex: Texture2D = load(FINGER_IMG)
		_finger = TextureRect.new()
		_finger.texture = tex
		_finger.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_finger.stretch_mode = TextureRect.STRETCH_SCALE
		_finger.mouse_filter = Control.MOUSE_FILTER_IGNORE   # tap neeche tile tak jaye
		_finger.z_index = 600
		var fw := _tw * FINGER_W_FRAC
		var fh := fw
		if tex != null and tex.get_width() > 0:
			fh = fw * float(tex.get_height()) / float(tex.get_width())
		_finger.size = Vector2(fw, fh)
		add_child(_finger)
	var target := _cell_center(rc.y, rc.x) - Vector2(_finger.size.x * FINGER_TIP.x, _finger.size.y * FINGER_TIP.y)
	if _finger_tw and _finger_tw.is_valid():
		_finger_tw.kill()
	if animate:
		_finger_tw = _finger.create_tween()
		_finger_tw.tween_property(_finger, "position", target, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_finger_tw.tween_callback(func(): _tut_bob(target))
	else:
		_finger.position = target
		_finger.modulate.a = 0.0
		_finger.create_tween().tween_property(_finger, "modulate:a", 1.0, 0.2)
		_tut_bob(target)

func _tut_bob(target: Vector2) -> void:
	if _finger == null or not is_instance_valid(_finger):
		return
	_finger_tw = _finger.create_tween().set_loops()
	_finger_tw.tween_property(_finger, "position:y", target.y + FINGER_BOB, 0.4).set_trans(Tween.TRANS_SINE)
	_finger_tw.tween_property(_finger, "position:y", target.y, 0.4).set_trans(Tween.TRANS_SINE)

func _tut_advance() -> void:
	if _tut_step == 0:
		_tut_step = 1
		_tut_point_at(_tut_b, true)
		return
	# dusri tile tap ho gayi -> finger hatao
	_tut_hide_finger()
	_tut_round += 1
	if _tut_round >= TUT_ROUNDS:
		_tut_finish()
	else:
		_tut_pending = true   # blast + settle ke baad agla round

func _tut_hide_finger() -> void:
	if _finger_tw and _finger_tw.is_valid():
		_finger_tw.kill()
	_finger_tw = null
	if is_instance_valid(_finger):
		_finger.queue_free()
	_finger = null
	
func _tut_finish() -> void:
	_tut_active = false
	_tut_pending = false
	_tut_hide_finger()
	_tut_mark_seen()
	tutorial_done.emit()
	
func set_refill(v: bool) -> void:
	refill_enabled = v

func freeze() -> void:
	frozen = true

func unfreeze() -> void:
	frozen = false
	if _remaining <= 0:
		cleared.emit()

func _make_tile(type_idx: int, r: int, c: int) -> Node:
	var sym = _symbols[type_idx]
	var tile = TILE_SCENE.instantiate()
	tile.box_aspect = _aspect
	add_child(tile)
	tile.setup(type_idx, sym["code"], sym["color"], 0, c, r, sym.get("image", ""),
		GameData.get_tileset_tile_bg(GameData.selected_tileset), sym.get("image_url", ""))
	tile.set_tile_size(_tw)
	tile.set_locked(false)
	tile.set_meta("rc", Vector2i(c, r))
	tile.tapped.connect(_on_tapped)
	return tile

func _fall_tile(tile, to: Vector2, row_count: float) -> float:
	var dur := maxf(FALL_MIN_SEC, row_count * FALL_SEC_PER_ROW)
	var tw = tile.create_tween()
	tw.tween_property(tile, "position", to, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return dur

# Har match par 2 naye tiles. Jodidar kuch matches baad aata hai, taaki pairs baju-baju na milen.
func _roll_refill_types() -> Array:
	var out: Array = []
	var type_count := maxi(_symbols.size(), 1)
	for _i in range(2):
		if not refill_enabled:
			# refill band: sirf baaki jodidar poore karo
			if _owed.is_empty():
				break
			out.append(_owed.pop_at(randi() % _owed.size()))
		elif _owed.size() >= OWED_TARGET:
			# ek purani tile ka jodidar bhejo
			out.append(_owed.pop_at(randi() % _owed.size()))
		else:
			# nayi type (jisme jodidar baad me aayega)
			var nt := randi() % type_count
			var tries := 0
			while (_owed.has(nt) or out.has(nt)) and tries < 20:
				nt = randi() % type_count
				tries += 1
			out.append(nt)
			_owed.append(nt)
	return out
# Khali jagah par upar ke tiles girte hain, phir (agar refill ON) upar se naye aate hain.
# Return: animation ka total time.
func _settle_columns() -> float:
	var longest := 0.0
	for c in range(cols):
		# is column me shape wali rows (upar se neeche)
		var mrows: Array = []
		for r in range(rows):
			if _mask[r][c]:
				mrows.append(r)
		if mrows.is_empty():
			continue

		# 1) gravity: mask wali rows me neeche ki taraf compact
		var w := mrows.size() - 1
		for k in range(mrows.size() - 1, -1, -1):
			var r: int = mrows[k]
			var t = _tiles[r][c]
			if t == null:
				continue
			var wr: int = mrows[w]
			if r != wr:
				_tiles[wr][c] = t
				_types[wr][c] = _types[r][c]
				_tiles[r][c] = null
				t.set_meta("rc", Vector2i(c, wr))
				longest = maxf(longest, _fall_tile(t, _cell_pos(wr, c), float(wr - r)))
			w -= 1

		# 2) bachi hui upar ki mask rows me naye tiles
		if not _refill_queue.is_empty():
			for k in range(w, -1, -1):
				if _refill_queue.is_empty():
					break
				var r: int = mrows[k]
				var type_idx: int = _refill_queue.pop_back()
				var tile = _make_tile(type_idx, r, c)
				var rows_above := float(k + 1)
				var target := _cell_pos(r, c)
				tile.position = Vector2(target.x, -(_th + GAP) * rows_above)
				_tiles[r][c] = tile
				_types[r][c] = type_idx
				_remaining += 1
				longest = maxf(longest, _fall_tile(tile, target, rows_above + 1.0))
	_refill_queue.clear()
	return longest
	
# ---------------------------------------------------------------
# Input
# ---------------------------------------------------------------
func _on_tapped(tile) -> void:
	if frozen or _busy or not is_instance_valid(tile):
		return
	var rc: Vector2i = tile.get_meta("rc")
	if _tiles[rc.y][rc.x] != tile:
		return

	if _tut_active:
		var need: Vector2i = _tut_a if _tut_step == 0 else _tut_b
		if rc != need:
			return
		_tut_advance()
		
	if _selected == null:
		_select(tile, rc)
		return

	if _selected == tile:
		_deselect()
		return

	var a := _sel_pos
	var ta = _selected
	_zoom_in(tile)
	SoundManager.play_tap()

	if _types[a.y][a.x] == _types[rc.y][rc.x]:
		var path := _find_path(a, rc)
		if not path.is_empty():
			_selected = null
			_sel_pos = Vector2i(-1, -1)
			_do_match(ta, a, tile, rc, path)
			return

	# jud nahi sakti -> blast nahi, dono tiles wapas apni jagah
	_selected = null
	_sel_pos = Vector2i(-1, -1)
	_reject(ta, tile)


func _select(tile, rc: Vector2i) -> void:
	_selected = tile
	_sel_pos = rc
	_zoom_in(tile)
	SoundManager.play_tap()
	SoundManager.vibrate(40)

func _deselect() -> void:
	if is_instance_valid(_selected):
		_zoom_out(_selected)
	_selected = null
	_sel_pos = Vector2i(-1, -1)


func _reject(ta, tb) -> void:
	_busy = true
	await get_tree().create_timer(REJECT_HOLD_SEC).timeout
	if not is_inside_tree():
		return
	if is_instance_valid(ta):
		_zoom_out(ta)
	if is_instance_valid(tb):
		_zoom_out(tb)
	await get_tree().create_timer(RETURN_SEC).timeout
	_busy = false


# ---------------------------------------------------------------
# Tile zoom (select) animation
# ---------------------------------------------------------------
func _kill_fx(tile) -> void:
	for k in ["fx_zoom", "fx_idle", "fx_out"]:
		if tile.has_meta(k):
			var tw = tile.get_meta(k)
			if tw is Tween and tw.is_valid():
				tw.kill()
			tile.remove_meta(k)

# zoom in + halka sa jhoomta (breathing) animation jab tak select hai
func _zoom_in(tile) -> void:
	_kill_fx(tile)
	tile.pivot_offset = Vector2(_tw, _th) / 2.0
	tile.z_index = 200
	_select_sparks(tile)
	var tw = tile.create_tween()
	tile.set_meta("fx_zoom", tw)
	tw.set_parallel(true)
	tw.tween_property(tile, "scale", Vector2(SELECT_SCALE, SELECT_SCALE), SELECT_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(tile, "rotation_degrees", 0.0, SELECT_SEC)
	tw.chain().tween_callback(func():
		if not is_instance_valid(tile):
			return
		var idle = tile.create_tween().set_loops()
		tile.set_meta("fx_idle", idle)
		idle.tween_property(tile, "rotation_degrees", 4.0, 0.16).set_trans(Tween.TRANS_SINE)
		idle.tween_property(tile, "rotation_degrees", -4.0, 0.32).set_trans(Tween.TRANS_SINE)
		idle.tween_property(tile, "rotation_degrees", 0.0, 0.16).set_trans(Tween.TRANS_SINE)
	)

# normal size + jagah par wapas
func _zoom_out(tile) -> void:
	_kill_fx(tile)
	var tw = tile.create_tween()
	tile.set_meta("fx_out", tw)
	tw.set_parallel(true)
	tw.tween_property(tile, "scale", Vector2.ONE, RETURN_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(tile, "rotation_degrees", 0.0, RETURN_SEC)
	tw.chain().tween_callback(func():
		if is_instance_valid(tile):
			tile.z_index = 0
	)

# ---------------------------------------------------------------
# Match + blast
# ---------------------------------------------------------------
func _do_match(ta, a: Vector2i, tb, b: Vector2i, path: Array) -> void:
	_busy = true
	_tiles[a.y][a.x] = null
	_tiles[b.y][b.x] = null
	_remaining -= 2

	if SHOW_CONNECT_LINE:
		_draw_line(path)
	SoundManager.vibrate(40)
	if is_instance_valid(ta):
		_kill_fx(ta)
	if is_instance_valid(tb):
		_kill_fx(tb)
	if is_instance_valid(ta):
		ta.hide_hint_glow()
	if is_instance_valid(tb):
		tb.hide_hint_glow()

	await get_tree().create_timer(LINE_SHOW_SEC if SHOW_CONNECT_LINE else 0.05).timeout
	if not is_inside_tree():
		return
	# unique blast: zoom -> fly to centre -> collide -> stars + circles burst
		# naye tiles ki type: ek hi random type ke 2 tiles (taaki har type even rahe)
	_refill_queue = _roll_refill_types()

	_collide_blast(ta, tb)
	# jab dono tiles takraate hain (impact), tabhi gravity + refill shuru
	await get_tree().create_timer(ZOOM_SEC + FLY_SEC + HIT_SEC).timeout
	if not is_inside_tree():
		return
	var settle := _settle_columns()
	await get_tree().create_timer(maxf(settle, FADE_SEC + 0.05) + 0.05).timeout
	if not is_inside_tree():
		return

	if _remaining <= 0:
		await get_tree().create_timer(0.3).timeout
		if is_inside_tree() and not frozen:
			cleared.emit()
		return

	if not _has_move():
		_reshuffle()
	if _tut_pending:
		_tut_pending = false
		if _tut_find_pair():
			_tut_step = 0
			_tut_begin()
		else:
			_tut_finish()
	_busy = false

func _draw_line(path: Array) -> void:
	var line := Line2D.new()
	line.width = LINE_WIDTH
	line.default_color = LINE_COLOR
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.z_index = 100
	for p in path:
		line.add_point(_cell_center(p.y, p.x))
	add_child(line)
	var t := line.create_tween()
	t.tween_interval(LINE_SHOW_SEC - 0.06)
	t.tween_property(line, "modulate:a", 0.0, 0.1)
	t.tween_callback(line.queue_free)

# ---------------------------------------------------------------
# Path finding: <= 2 turns, may run outside the grid (1 cell border)
# ---------------------------------------------------------------
func _is_empty(r: int, c: int) -> bool:
	if r < -1 or r > rows or c < -1 or c > cols:
		return false
	if r < 0 or r >= rows or c < 0 or c >= cols:
		return true
	return _tiles[r][c] == null

# a, b are Vector2i(x = col, y = row). Returns the list of cells (empty = no path).
func _find_path(a: Vector2i, b: Vector2i) -> Array:
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var best := {}
	var queue: Array = [{"p": a, "d": -1, "t": 0, "path": [a]}]
	var head := 0
	while head < queue.size():
		var s = queue[head]
		head += 1
		for nd in range(4):
			var turns: int = s["t"] + (1 if (s["d"] != -1 and nd != s["d"]) else 0)
			if turns > 2:
				continue
			var np: Vector2i = s["p"] + dirs[nd]
			if np.y < -1 or np.y > rows or np.x < -1 or np.x > cols:
				continue
			if np == b:
				var done: Array = s["path"].duplicate()
				done.append(np)
				return done
			if not _is_empty(np.y, np.x):
				continue
			var key := "%d,%d,%d" % [np.x, np.y, nd]
			if best.has(key) and best[key] <= turns:
				continue
			best[key] = turns
			var np_path: Array = s["path"].duplicate()
			np_path.append(np)
			queue.append({"p": np, "d": nd, "t": turns, "path": np_path})
	return []

func _has_move() -> bool:
	var by_type := {}
	for r in range(rows):
		for c in range(cols):
			if _tiles[r][c] == null:
				continue
			var t: int = _types[r][c]
			if not by_type.has(t):
				by_type[t] = []
			by_type[t].append(Vector2i(c, r))
	for t in by_type.keys():
		var list: Array = by_type[t]
		for i in range(list.size()):
			for j in range(i + 1, list.size()):
				if not _find_path(list[i], list[j]).is_empty():
					return true
	return false

# No move left -> remaining tiles are mixed again automatically.
func _reshuffle() -> void:
	var cells: Array = []
	var types: Array = []
	for r in range(rows):
		for c in range(cols):
			if _tiles[r][c] != null:
				cells.append(Vector2i(c, r))
				types.append(_types[r][c])
	for _attempt in range(100):
		types.shuffle()
		for i in range(cells.size()):
			_types[cells[i].y][cells[i].x] = types[i]
		if _has_move():
			break
	for i in range(cells.size()):
		var tile = _tiles[cells[i].y][cells[i].x]
		var sym = _symbols[types[i]]
		if is_instance_valid(tile):
			tile.play_shuffle_flip(types[i], sym["code"], sym["color"], sym.get("image", ""), sym.get("image_url", ""))

# ---------------------------------------------------------------
# Unique blast: zoom -> centre -> collide -> star + round burst
# ---------------------------------------------------------------
var _star_cache: Texture2D = null
var _circle_cache: Texture2D = null

func _collide_blast(ta, tb) -> void:
	var center := Vector2(
		_ox + (cols * _tw + (cols - 1) * GAP) / 2.0,
		_oy + (rows * _th + (rows - 1) * GAP) / 2.0)
	var half := Vector2(_tw, _th) / 2.0
	var apart := _tw * 0.62
	var tiles := [ta, tb]
	var dirs := [-1.0, 1.0]
	for i in range(2):
		var t = tiles[i]
		if not is_instance_valid(t):
			continue
		var d: float = dirs[i]
		t.z_index = 300
		t.pivot_offset = half
		var tw = t.create_tween()
		# 1) zoom in place
		tw.tween_property(t, "scale", Vector2(ZOOM_SCALE, ZOOM_SCALE), ZOOM_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		# 2) fly to the centre (stop just apart from each other)
		tw.tween_property(t, "position", center - half + Vector2(apart * d, 0), FLY_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(t, "rotation_degrees", -10.0 * d, FLY_SEC)
		# 3) slam into each other
		tw.tween_property(t, "position", center - half + Vector2(_tw * 0.08 * d, 0), HIT_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(t, "rotation_degrees", 0.0, HIT_SEC)
		if i == 0:
			tw.tween_callback(func(): _impact_fx(center))
		# 4) vanish
		tw.tween_property(t, "scale", Vector2(ZOOM_SCALE * 1.4, ZOOM_SCALE * 1.4), FADE_SEC)
		tw.parallel().tween_property(t, "modulate:a", 0.0, FADE_SEC)
		tw.tween_callback(t.queue_free)

func _impact_fx(pos: Vector2) -> void:
	SoundManager.play_success()
	_burst(pos, _get_star_tex(), 18, 200.0, 460.0, 0.35, 0.9, 0.75)
	_burst(pos, _get_circle_tex(), 28, 120.0, 380.0, 0.25, 0.7, 0.65)

	# soft, blurred glow ring (sharp border hata diya)
	var ring := TextureRect.new()
	ring.texture = _get_soft_ring_tex()
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.size = Vector2(RING_SIZE, RING_SIZE)
	ring.position = pos - ring.size / 2.0
	ring.pivot_offset = ring.size / 2.0
	ring.scale = Vector2(0.2, 0.2)
	ring.modulate = Color(1, 0.95, 0.55, RING_ALPHA)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.z_index = 390
	add_child(ring)
	var rt := ring.create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector2(RING_END_SCALE, RING_END_SCALE), 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rt.tween_property(ring, "modulate:a", 0.0, 0.35)
	rt.chain().tween_callback(ring.queue_free)


func _burst(pos: Vector2, tex: Texture2D, amount: int, vmin: float, vmax: float, smin: float, smax: float, life: float) -> void:
	var p := CPUParticles2D.new()
	p.texture = tex
	p.amount = (amount / 2) if Tile.LOW_END else amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.position = pos
	p.z_index = 400
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 10.0
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2(0, 260)
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.scale_amount_min = smin
	p.scale_amount_max = smax
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = fade
	var color_grad := Gradient.new()
	var offs := PackedFloat32Array()
	var arr := PackedColorArray()
	for i in range(BURST_COLORS.size()):
		offs.append(float(i) / float(maxi(BURST_COLORS.size() - 1, 1)))
		arr.append(BURST_COLORS[i])
	color_grad.offsets = offs
	color_grad.colors = arr
	p.color_initial_ramp = color_grad
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.4).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free()
	)


func _get_star_tex() -> Texture2D:
	if _star_cache != null:
		return _star_cache
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var pts := PackedVector2Array()
	for i in range(10):
		var ang := -PI / 2.0 + float(i) * PI / 5.0
		var r := 30.0 if i % 2 == 0 else 13.0
		pts.append(Vector2(32.0 + cos(ang) * r, 32.0 + sin(ang) * r))
	for y in range(n):
		for x in range(n):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
				img.set_pixel(x, y, Color(1, 1, 1, 1))
	_star_cache = ImageTexture.create_from_image(img)
	return _star_cache


func _get_circle_tex() -> Texture2D:
	if _circle_cache != null:
		return _circle_cache
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in range(n):
		for x in range(n):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(n / 2.0, n / 2.0))
			img.set_pixel(x, y, Color(1, 1, 1, clampf(n / 2.0 - d, 0.0, 1.0)))
	_circle_cache = ImageTexture.create_from_image(img)
	return _circle_cache

# Radial gradient: beech me khali, ring ke paas halka glow, kinare par fade = blurred ring
var _soft_ring_cache: Texture2D = null

func _get_soft_ring_tex() -> Texture2D:
	if _soft_ring_cache != null:
		return _soft_ring_cache
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.72, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 0.0),
		Color(1, 1, 1, 0.0),
		Color(1, 1, 1, 1.0),
		Color(1, 1, 1, 0.0),
	])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 128
	gt.height = 128
	_soft_ring_cache = gt
	return _soft_ring_cache

# ---------------------------------------------------------------
# Tile click sparkles: tile ke PICHE se thode chhote dots + mini cubes
# ---------------------------------------------------------------
var _dot_cache: Texture2D = null
var _mini_cube_cache: Texture2D = null

func _select_sparks(tile) -> void:
	if SPARK_DOTS > 0:
		_spark_emitter(tile, _get_dot_tex(), SPARK_DOTS, SPARK_DOT_SCALE)
	if SPARK_CUBES > 0:
		_spark_emitter(tile, _get_mini_cube_tex(), SPARK_CUBES, SPARK_CUBE_SCALE)

func _spark_emitter(tile, tex: Texture2D, amount: int, scale_range: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.texture = tex
	p.amount = (amount / 2) if Tile.LOW_END else amount
	p.lifetime = SPARK_LIFE
	p.one_shot = true
	p.explosiveness = 0.9
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	p.emission_sphere_radius = maxf(_tw * 0.38, 4.0)
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = SPARK_SPEED_MIN
	p.initial_velocity_max = SPARK_SPEED_MAX
	p.radial_accel_min = 10.0
	p.radial_accel_max = 30.0
	p.angular_velocity_min = -200.0
	p.angular_velocity_max = 200.0
	p.scale_amount_min = scale_range.x
	p.scale_amount_max = scale_range.y
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	p.color_ramp = fade
	var color_grad := Gradient.new()
	var offs := PackedFloat32Array()
	var arr := PackedColorArray()
	for i in range(BURST_COLORS.size()):
		offs.append(float(i) / float(maxi(BURST_COLORS.size() - 1, 1)))
		arr.append(BURST_COLORS[i])
	color_grad.offsets = offs
	color_grad.colors = arr
	p.color_initial_ramp = color_grad
	tile.add_child(p)
	p.show_behind_parent = true      # tile ke peeche se nikle
	p.position = Vector2(_tw, _th) / 2.0
	p.emitting = true
	get_tree().create_timer(SPARK_LIFE + 0.3).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free()
	)

func _get_dot_tex() -> Texture2D:
	if _dot_cache != null:
		return _dot_cache
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 32
	gt.height = 32
	_dot_cache = gt
	return _dot_cache

func _get_mini_cube_tex() -> Texture2D:
	if _mini_cube_cache != null:
		return _mini_cube_cache
	var n := 48
	var r := 12.0
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in range(n):
		for x in range(n):
			var px := absf(x + 0.5 - n / 2.0) - (n / 2.0 - r)
			var py := absf(y + 0.5 - n / 2.0) - (n / 2.0 - r)
			var d := Vector2(maxf(px, 0.0), maxf(py, 0.0)).length() + minf(maxf(px, py), 0.0) - r
			var a := clampf(0.5 - d, 0.0, 1.0)
			var shade := lerpf(1.0, 0.72, float(y) / float(n))
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	_mini_cube_cache = ImageTexture.create_from_image(img)
	return _mini_cube_cache
