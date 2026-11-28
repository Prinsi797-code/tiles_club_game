class_name LevelShapes
extends RefCounted
# Single source of truth for the board silhouette of every level.
# Both GameData (level-select preview thumbnail) and GameScreen (the
# real playable board) call into this, so the preview can never show a
# different silhouette than what the player actually plays.
#
# HOW SHAPES WORK
# ---------------
# ODD levels  -> one of the hand-drawn 11x11 picture masks (heart, chair,
#                house, crown, butterfly, ...) OR (level 16+) one of the
#                IMAGE shapes from res://images/shapes/shap1.png ... shapN.png.
#                From the 2nd time a hand-drawn picture comes round it gets
#                its own rotated/flipped/notched variant (image shapes
#                always stay upright).
# EVEN levels -> a "gen_<level>" shape built from a PATTERN FAMILY (rings,
#                crosses, diamonds with holes, corner blocks, stripes,
#                chevrons, bow-ties, X, frames, triangles, dot grids ...).
#                Consecutive even levels always use a different family, and
#                every level gets its own random size/thickness/outer cut /
#                flip / notches, so boards look different from each other.
#
# To ADD a new hand-drawn shape: draw another 11x11 entry in MASK_SHAPES
# (rows exactly 11 chars, "#" = tile, "." = empty) and add its id to SHAPES.
# To ADD a new image shape: just drop shapN.png (transparent background)
# into res://images/shapes/ - it is picked up automatically.
# To ADD a new generated family: add a branch in _pattern_cell() and raise
# PATTERN_FAMILIES.
#
# Difficulty table (tile counts always land on a multiple of 3, since
# matches are triples):
#   Easy   : levels 1-15   -> 36-60 tiles,   3-4 layers
#   Medium : levels 16-40  -> 63-99 tiles,   4-5 layers
#   Hard   : levels 41-70  -> 102-141 tiles, 5-7 layers
#   Endgame: levels 71-2600 -> 141 -> 210 tiles, 7 -> 9 layers (see MAX_* below)

const MASK_SHAPES := {
	"heart": [
		"...........",
		".##.....##.",
		"###########",
		"###########",
		"###########",
		".#########.",
		"..#######..",
		"...#####...",
		"....###....",
		".....#.....",
		"...........",
	],
	"square": [
		"...........",
		".#########.",
		".#########.",
		".#########.",
		".#########.",
		".#########.",
		".#########.",
		".#########.",
		".#########.",
		".#########.",
		"...........",
	],
	"rectangle": [
		"...........",
		"...........",
		"###########",
		"###########",
		"###########",
		"###########",
		"###########",
		"###########",
		"...........",
		"...........",
		"...........",
	],
	"box": [
		"###########",
		"###########",
		"##.......##",
		"##.......##",
		"##.......##",
		"##.......##",
		"##.......##",
		"##.......##",
		"##.......##",
		"###########",
		"###########",
	],
	"chair": [
		".......###.",
		".......###.",
		".......###.",
		".......###.",
		"..#########",
		"..#########",
		"..#########",
		"..##....##.",
		"..##....##.",
		"..##....##.",
		"...........",
	],
	"star": [
		".....#.....",
		"....###....",
		"....###....",
		"###########",
		".#########.",
		"..#######..",
		"...#####...",
		"...##.##...",
		"..##...##..",
		".##.....##.",
		"...........",
	],
	"diamond": [
		".....#.....",
		"....###....",
		"...#####...",
		"..#######..",
		".#########.",
		"###########",
		".#########.",
		"..#######..",
		"...#####...",
		"....###....",
		".....#.....",
	],
	"circle": [
		"...#####...",
		"..#######..",
		".#########.",
		"###########",
		"###########",
		"###########",
		"###########",
		"###########",
		".#########.",
		"..#######..",
		"...#####...",
	],
	"cross": [
		"...........",
		"....###....",
		"....###....",
		"....###....",
		"###########",
		"###########",
		"###########",
		"....###....",
		"....###....",
		"....###....",
		"...........",
	],
	"triangle": [
		".....#.....",
		"....###....",
		"....###....",
		"...#####...",
		"...#####...",
		"..#######..",
		"..#######..",
		".#########.",
		".#########.",
		"###########",
		"###########",
	],
	"arrow": [
		".....#.....",
		"....###....",
		"...#####...",
		"..#######..",
		".#########.",
		"###########",
		"...#####...",
		"...#####...",
		"...#####...",
		"...#####...",
		"...#####...",
	],
	"hourglass": [
		"###########",
		"###########",
		".#########.",
		"..#######..",
		"...#####...",
		"....###....",
		"...#####...",
		"..#######..",
		".#########.",
		"###########",
		"###########",
	],
	"house": [
		".....#.....",
		"....###....",
		"...#####...",
		"..#######..",
		".#########.",
		"###########",
		".#########.",
		".#########.",
		".#########.",
		".#########.",
		".#########.",
	],
	"tree": [
		".....#.....",
		"....###....",
		"...#####...",
		"..#######..",
		"...#####...",
		"..#######..",
		".#########.",
		"###########",
		"....###....",
		"....###....",
		"....###....",
	],
	"boat": [
		".....#.....",
		".....##....",
		".....###...",
		".....####..",
		".....#####.",
		".....#.....",
		"###########",
		".#########.",
		"..#######..",
		"...........",
		"...........",
	],
	"crown": [
		"#....#....#",
		"##...#...##",
		"##..###..##",
		"###.###.###",
		"###########",
		"###########",
		".#########.",
		".#########.",
		".#########.",
		"...........",
		"...........",
	],
	"letter_x": [
		"##.......##",
		"###.....###",
		".###...###.",
		"..###.###..",
		"...#####...",
		"....###....",
		"...#####...",
		"..###.###..",
		".###...###.",
		"###.....###",
		"##.......##",
	],
	"ring": [
		"...#####...",
		"..#######..",
		".###...###.",
		".##.....##.",
		"##.......##",
		"##.......##",
		"##.......##",
		".##.....##.",
		".###...###.",
		"..#######..",
		"...#####...",
	],
	"butterfly": [
		"###.....###",
		"#####.#####",
		"###########",
		".####.####.",
		"..###.###..",
		"...##.##...",
		"..###.###..",
		".####.####.",
		"###########",
		"#####.#####",
		"###.....###",
	],
	"flower": [
		"..##...##..",
		".####.####.",
		".####.####.",
		"..##...##..",
		"...#####...",
		"..#######..",
		"...#####...",
		"..##...##..",
		".####.####.",
		".####.####.",
		"..##...##..",
	]
}

# Shape ids in their canonical order. Level assignment shuffles this
# per "cycle" so the order feels random but never repeats a shape
# before all the others have been played.
const SHAPES := [
	"heart",
	"square",
	"rectangle",
	"box",
	"chair",
	"star",
	"diamond",
	"circle",
	"cross",
	"triangle",
	"arrow",
	"hourglass",
	"house",
	"tree",
	"boat",
	"crown",
	"letter_x",
	"ring",
	"butterfly",
	"flower"
]

# --- IMAGE SHAPES (res://images/shapes/shap1.png, shap2.png, ...) ---
# Jitni images folder me daaloge (shap1..shapN) utni apne aap level 16+ ke
# pool me aa jayengi. Naya image add karne par kuch aur change nahi karna.
# Image: transparent background + solid (black) silhouette.
const IMG_SHAPE_DIR := "res://images/shapes/"
const IMG_SHAPE_PREFIX := "shap"
const IMG_SHAPE_MAX := 200            # itne number tak dhoondega (gap aaye to skip)
const IMAGE_ALPHA_MIN := 0.45         # chhota = shape mota, bada = patla
static var _image_ids_cache: Array = []
static var _image_ids_ready := false
static var _image_mask_cache: Dictionary = {}


static func image_shape_ids() -> Array:
	if _image_ids_ready:
		return _image_ids_cache
	_image_ids_ready = true
	for i in range(1, IMG_SHAPE_MAX + 1):
		if ResourceLoader.exists("%s%s%d.png" % [IMG_SHAPE_DIR, IMG_SHAPE_PREFIX, i]):
			_image_ids_cache.append("%s%d" % [IMG_SHAPE_PREFIX, i])
	return _image_ids_cache


static func is_image_shape(shape_id: String) -> bool:
	return shape_id.begins_with(IMG_SHAPE_PREFIX) and shape_id.substr(IMG_SHAPE_PREFIX.length()).is_valid_int()


# Hand-drawn shapes + all image shapes (used from level 16 up).
static func all_shapes() -> Array:
	return SHAPES + image_shape_ids()


static func _image_mask(shape_id: String, size: int) -> PackedByteArray:
	var key = "%s|%d" % [shape_id, size]
	if _image_mask_cache.has(key):
		return _image_mask_cache[key]
	var mask = PackedByteArray()
	mask.resize(size * size)
	var path = "%s%s.png" % [IMG_SHAPE_DIR, shape_id]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	var ok = false
	if tex != null:
		var img: Image = tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			var used = img.get_used_rect()       # faltu transparent border hatao
			if used.size.x > 0 and used.size.y > 0:
				img = img.get_region(used)
				var w = img.get_width()
				var h = img.get_height()
				var side = maxi(w, h)            # square me center, shape na bigde
				var sq = Image.create(side, side, false, Image.FORMAT_RGBA8)
				sq.blit_rect(img, Rect2i(0, 0, w, h), Vector2i((side - w) / 2, (side - h) / 2))
				sq.resize(size, size, Image.INTERPOLATE_BILINEAR)
				for row in range(size):
					for col in range(size):
						if sq.get_pixel(col, row).a >= IMAGE_ALPHA_MIN:
							mask[row * size + col] = 1
				mask = _remove_small_components(mask, size, 3)
				mask = _largest_component(mask, size)
				ok = mask.has(1)
	if not ok:
		# image na mile / khali nikle -> diamond
		var center = (size - 1) / 2.0
		for row in range(size):
			for col in range(size):
				mask[row * size + col] = 1 if (absf(col - center) + absf(row - center)) <= center else 0
	_image_mask_cache[key] = mask
	return mask


const DIFFICULTY_TABLE := {
	"easy":   {"min_tiles": 36,  "max_tiles": 60,  "min_layers": 3, "max_layers": 4},
	"medium": {"min_tiles": 63,  "max_tiles": 99,  "min_layers": 4, "max_layers": 5},
	"hard":   {"min_tiles": 102, "max_tiles": 141, "min_layers": 5, "max_layers": 7},
}

const MASK_SIZE := 11

# --- long-game scaling (levels 1 .. MAX_LEVEL) -------------------------
# Up to level 70 the DIFFICULTY_TABLE above is used as-is. After level 70
# the board keeps GROWING slowly all the way to MAX_LEVEL: tile count goes
# from 141 -> MAX_TILES and layers from 7 -> MAX_LAYERS. The curve is a
# square-root, so the first levels after 70 grow noticeably and the growth
# then flattens out (a board with 210 tiles is already very dense on a phone
# screen - going far beyond that makes the tiles too small to tap).
# Change these 3 numbers to make the endgame bigger/smaller.
const MAX_LEVEL := 2600
const MAX_TILES := 210
const MAX_LAYERS := 9
const SCALE_START_LEVEL := 70   # where the DIFFICULTY_TABLE "hard" band ends


# 0..1 progress from SCALE_START_LEVEL to MAX_LEVEL, eased (sqrt).
static func _late_progress(level: int) -> float:
	var t = clampf(float(level - SCALE_START_LEVEL) / float(MAX_LEVEL - SCALE_START_LEVEL), 0.0, 1.0)
	return sqrt(t)


static func difficulty_for_level(level: int) -> String:
	if level <= 15:
		return "easy"
	elif level <= 40:
		return "medium"
	return "hard"


# 0..1 progress through the current difficulty band, so tile count and
# layer count ramp up smoothly instead of jumping straight to a band's
# max the moment it starts.
static func _band_progress(level: int, difficulty: String) -> float:
	var lo: int
	var hi: int
	match difficulty:
		"easy":
			lo = 1; hi = 15
		"medium":
			lo = 16; hi = 40
		_:
			lo = 41; hi = 70  # stays at hard-max beyond level 70
	if hi <= lo:
		return 1.0
	return clampf(float(level - lo) / float(hi - lo), 0.0, 1.0)


static func target_tile_count(level: int) -> int:
	if level > SCALE_START_LEVEL:
		var hard_max = float(DIFFICULTY_TABLE["hard"]["max_tiles"])
		var big = int(round(lerp(hard_max, float(MAX_TILES), _late_progress(level))))
		big -= big % 3
		return big
	var diff = difficulty_for_level(level)
	var t = DIFFICULTY_TABLE[diff]
	var p = _band_progress(level, diff)
	var n = int(round(lerp(float(t["min_tiles"]), float(t["max_tiles"]), p)))
	n -= n % 3
	return max(n, 9)


static func target_layer_count(level: int) -> int:
	if level > SCALE_START_LEVEL:
		var hard_layers = float(DIFFICULTY_TABLE["hard"]["max_layers"])
		return clampi(int(round(lerp(hard_layers, float(MAX_LAYERS), _late_progress(level)))), int(hard_layers), MAX_LAYERS)
	var diff = difficulty_for_level(level)
	var t = DIFFICULTY_TABLE[diff]
	var p = _band_progress(level, diff)
	return clampi(int(round(lerp(float(t["min_layers"]), float(t["max_layers"]), p))), t["min_layers"], t["max_layers"])


# Shapes that still read clearly when a level only has ~21-33 tiles to
# draw with (i.e. a small grid). The fiddly ones - flower, butterfly,
# letter_x, ring, crown, tree, boat, chair - need more tiles before
# they look like anything, so Easy levels (1-15) only pull from this
# list and everything from level 16 up can use all_shapes().
const SIMPLE_SHAPES := [
	"square", "rectangle", "box", "diamond", "circle", "cross",
	"triangle", "arrow", "hourglass", "house", "star", "heart",
]


# --- which shape does a level get ------------------------------------
# Deterministic (same level -> same shape every time it's opened), but
# built as a shuffled PERMUTATION of the pool per cycle instead of a
# plain hash. That guarantees levels 1..N use N different shapes, then
# N+1..2N use those same N shapes in a fresh order, and the boundary
# between two cycles never repeats a shape back-to-back.
static func _cycle_permutation(pool: Array, cycle: int) -> Array:
	var arr = pool.duplicate()
	var rng = RandomNumberGenerator.new()
	rng.seed = 1013 + cycle * 7919
	for i in range(arr.size() - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
	return arr


static func shape_for_level(level: int) -> String:
	var lvl = max(level, 1)
	# EVEN levels get a generated pattern shape (see _pattern_cell) that is
	# derived from the level number itself, so it is never stored anywhere.
	# ODD levels get one of the picture shapes (heart, house, star, chair,
	# image shapes ...) so recognisable silhouettes keep showing
	# up too. Either way two levels in a row can never look alike.
	if lvl % 2 == 0:
		return "gen_%d" % lvl

	var easy = difficulty_for_level(lvl) == "easy"
	var pool = SIMPLE_SHAPES if easy else all_shapes()
	var seed_offset = 0 if easy else 500
	var base_index = ((lvl - 1) / 2) if easy else ((lvl - 15) / 2)
	var n = pool.size()
	if n == 0:
		return "diamond"
	var idx = base_index % n
	var cycle = base_index / n
	var perm = _cycle_permutation(pool, cycle + seed_offset)
	if idx == 0 and cycle > 0 and n > 1:
		var prev = _cycle_permutation(pool, cycle - 1 + seed_offset)
		if perm[0] == prev[n - 1]:
			var tmp = perm[0]
			perm[0] = perm[1]
			perm[1] = tmp
	# First time through the pool each hand-drawn picture appears exactly
	# as drawn. From the 2nd time on, the level gets its OWN variant of
	# that picture ("heart@1043": rotated/flipped + a few notches/bumps
	# seeded by the level number) so no two levels ever share a silhouette.
	# Image shapes are not in MASK_SHAPES, so they always stay upright.
	if cycle > 0 and MASK_SHAPES.has(perm[idx]):
		return "%s@%d" % [perm[idx], lvl]
	return perm[idx]


# --- generated pattern shapes ----------------------------------------
# A "gen_<n>" shape id is drawn on the fly: a pattern FAMILY (ring, cross,
# diamond-with-hole, corner blocks, stripes, chevron, bow-tie, X, frame,
# triangle, dot grid ...) is evaluated for every cell of the board's own
# grid, optionally cut by a round/octagon outer boundary, flipped, given a
# centre hole and a few nibbled notches. The id carries the seed, so the
# same level always regenerates the exact same board.
static var _generated_cache: Dictionary = {}
static var _variant_cache: Dictionary = {}

const PATTERN_FAMILIES := 14

static func _variant_mask(shape_id: String) -> PackedByteArray:
	if _variant_cache.has(shape_id):
		return _variant_cache[shape_id]
	var n = MASK_SIZE
	var result = PackedByteArray()
	var parts = shape_id.split("@")
	if parts.size() != 2 or not MASK_SHAPES.has(parts[0]):
		_variant_cache[shape_id] = result   # empty -> caller falls back
		return result
	var rows: Array = MASK_SHAPES[parts[0]]
	var seed_val = int(parts[1])

	var src = PackedByteArray()
	src.resize(n * n)
	for r in range(n):
		for c in range(n):
			src[r * n + c] = 1 if String(rows[r])[c] == "#" else 0

	var t = seed_val % 8
	var m = PackedByteArray()
	m.resize(n * n)
	for r in range(n):
		for c in range(n):
			var cc = (n - 1 - c) if t >= 4 else c
			var sr = r
			var sc = cc
			match t % 4:
				1:
					sr = n - 1 - cc
					sc = r
				2:
					sr = n - 1 - r
					sc = n - 1 - cc
				3:
					sr = cc
					sc = n - 1 - r
			m[r * n + c] = src[sr * n + sc]

	var rng = RandomNumberGenerator.new()
	rng.seed = seed_val * 7919 + 13
	var tweaks = 4 + rng.randi() % 5
	for _i in range(tweaks):
		var c = rng.randi_range(0, n - 1)
		var r = rng.randi_range(0, n - 1)
		var filled_nb = 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nc = c + d.x
			var nr = r + d.y
			if nc >= 0 and nr >= 0 and nc < n and nr < n and m[nr * n + nc] == 1:
				filled_nb += 1
		if m[r * n + c] == 1:
			if filled_nb < 4:      # only nibble cells on the outline
				m[r * n + c] = 0
		elif filled_nb > 0:        # only grow next to existing tiles
			m[r * n + c] = 1

	m = _largest_component(m, n)
	var count = 0
	for v in m:
		count += v
	if count < 14:
		m = src   # tweaks ate too much - use the plain rotated/flipped picture
	_variant_cache[shape_id] = m
	return m

static func is_generated(shape_id: String) -> bool:
	return shape_id.begins_with("gen_")

static func _largest_component(mask: PackedByteArray, w: int) -> PackedByteArray:
	var seen = PackedByteArray()
	seen.resize(w * w)
	var best: Array = []
	for start in range(w * w):
		if mask[start] == 0 or seen[start] == 1:
			continue
		var group: Array = []
		var queue: Array = [start]
		seen[start] = 1
		while not queue.is_empty():
			var idx = queue.pop_back()
			group.append(idx)
			var r = idx / w
			var c = idx % w
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nc = c + d.x
				var nr = r + d.y
				if nc < 0 or nr < 0 or nc >= w or nr >= w:
					continue
				var nidx = nr * w + nc
				if mask[nidx] == 1 and seen[nidx] == 0:
					seen[nidx] = 1
					queue.append(nidx)
		if group.size() > best.size():
			best = group
	var out = PackedByteArray()
	out.resize(w * w)
	for idx in best:
		out[idx] = 1
	return out

static func _remove_small_components(mask: PackedByteArray, w: int, min_size: int) -> PackedByteArray:
	var seen = PackedByteArray()
	seen.resize(w * w)
	var out = PackedByteArray()
	out.resize(w * w)
	for start in range(w * w):
		if mask[start] == 0 or seen[start] == 1:
			continue
		var group: Array = []
		var queue: Array = [start]
		seen[start] = 1
		while not queue.is_empty():
			var idx = queue.pop_back()
			group.append(idx)
			var r = idx / w
			var c = idx % w
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nc = c + d.x
				var nr = r + d.y
				if nc < 0 or nr < 0 or nc >= w or nr >= w:
					continue
				var nidx = nr * w + nc
				if mask[nidx] == 1 and seen[nidx] == 0:
					seen[nidx] = 1
					queue.append(nidx)
		if group.size() >= min_size:
			for idx in group:
				out[idx] = 1
	return out


static func _filled_neighbors(mask: PackedByteArray, w: int, col: int, row: int) -> int:
	var n = 0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nc = col + d.x
		var nr = row + d.y
		if nc >= 0 and nr >= 0 and nc < w and nr < w and mask[nr * w + nc] == 1:
			n += 1
	return n


static func _pattern_cell(fam: int, t: float, t2: float, col: int, row: int, size: int, u: float, v: float) -> bool:
	var a = absf(u)
	var b = absf(v)
	var ci = mini(col, size - 1 - col)   # mirrored indices keep stripes symmetric
	var ri = mini(row, size - 1 - row)
	match fam:
		0:   # square ring (frame with a hole)
			return maxf(a, b) >= lerpf(0.30, 0.62, t)
		1:   # round ring
			var d = sqrt(a * a + b * b)
			return d >= lerpf(0.30, 0.6, t) and d <= 1.2
		2:   # plus / cross
			var w = lerpf(0.22, 0.48, t)
			return a <= w or b <= w
		3:   # diamond ring
			var s = a + b
			return s >= lerpf(0.25, 0.5, t) and s <= 1.15
		4:   # four corner blocks split by a cross-shaped gap
			var gap = lerpf(0.12, 0.3, t)
			return a >= gap and b >= gap
		5:   # vertical bars (width 2-3, gap 1)
			var bw = 2 + int(t * 2.0)
			return (ci % (bw + 1)) != bw
		6:   # horizontal bars (width 2-3, gap 1)
			var bw2 = 2 + int(t * 2.0)
			return (ri % (bw2 + 1)) != bw2
		7:   # chevron (V shape), a second chevron on some levels
			var th = lerpf(0.28, 0.45, t)
			var line = -1.1 * a + 0.55
			if absf(v - line) <= th:
				return true
			return t2 > 0.5 and absf(v - (line + 0.9)) <= th
		8:   # bow-tie (wide at the left and right)
			return b <= a * 0.9 + lerpf(0.08, 0.3, t)
		9:   # hourglass (wide at the top and bottom)
			return a <= b * 0.9 + lerpf(0.08, 0.3, t)
		10:  # X
			return absf(a - b) <= lerpf(0.22, 0.38, t)
		11:  # frame with a block in the middle
			var m = maxf(a, b)
			return m >= lerpf(0.62, 0.78, t) or m <= lerpf(0.18, 0.34, t2)
		12:  # triangle (solid or outline only)
			var halfw = (v + 1.0) * 0.52 + 0.04
			if a > halfw:
				return false
			if t2 > 0.6 and a < halfw - 0.5:
				return false
			return true
		13:  # grid of small clusters separated by 1-tile gaps
			var p = 2 + int(t * 2.0)
			return (ci % (p + 1)) != p and (ri % (p + 1)) != p
		_:
			return true


static func _generated_mask(shape_id: String, size: int) -> PackedByteArray:
	var key = "%s|%d" % [shape_id, size]
	if _generated_cache.has(key):
		return _generated_cache[key]
	var seed_val = int(shape_id.substr(4))
	var rng = RandomNumberGenerator.new()
	rng.seed = 7919 * (seed_val + 31) + 104729

	# Family: walks through ALL families in order, then reshuffles by +5, so
	# two consecutive generated levels never share a family.
	var idx = seed_val / 2
	var cycle = idx / PATTERN_FAMILIES
	var fam = (idx + cycle * 5) % PATTERN_FAMILIES
	var bound = rng.randi() % 4      # 0/3 = none, 1 = round cut, 2 = corner cut
	var t = rng.randf()
	var t2 = rng.randf()
	var flip = rng.randi() % 2 == 0
	var centre_hole = rng.randf() > 0.78
	var tweaks = rng.randi() % 4

	var mask = PackedByteArray()
	mask.resize(size * size)
	for row in range(size):
		for col in range(size):
			var u = ((float(col) + 0.5) / float(size)) * 2.0 - 1.0
			var v = ((float(row) + 0.5) / float(size)) * 2.0 - 1.0
			if flip:
				v = -v
			var a = absf(u)
			var b = absf(v)
			if bound == 1 and (a * a + b * b) > 1.15:
				continue
			if bound == 2 and (a + b) > 1.45:
				continue
			if centre_hole and a < 0.2 and b < 0.2:
				continue
			if _pattern_cell(fam, t, t2, col, row, size, u, v):
				mask[row * size + col] = 1

	var count = 0
	for v2 in mask:
		count += v2

	# Nibble a few outline cells (mirrored left/right) for extra variety.
	if count > 24:
		var half = (size - 1) / 2
		for _i in range(tweaks):
			var c = rng.randi_range(0, half)
			var r = rng.randi_range(0, size - 1)
			for cc in [c, size - 1 - c]:
				var mi = r * size + cc
				if mask[mi] == 1 and _filled_neighbors(mask, size, cc, r) < 4:
					mask[mi] = 0

	mask = _remove_small_components(mask, size, 4)
	count = 0
	for v3 in mask:
		count += v3

	# Safety net: a pattern that came out nearly empty at a tiny grid size
	# falls back to a plain diamond so the level is always playable.
	if count < 10:
		var center = (size - 1) / 2.0
		for row in range(size):
			for col in range(size):
				mask[row * size + col] = 1 if (absf(col - center) + absf(row - center)) <= center else 0

	_generated_cache[key] = mask
	return mask


# --- silhouette tests -------------------------------------------------

static func shape_contains_base(shape_id: String, size: int, col: int, row: int) -> bool:
	if size <= 0:
		return false
	# Image shapes (shap1, shap2, ...) are read from their PNG at the board's
	# real grid size, no 11x11 rescaling.
	if is_image_shape(shape_id):
		return _image_mask(shape_id, size)[row * size + col] == 1
	var mr = clampi(int(floor((float(row) + 0.5) * MASK_SIZE / float(size))), 0, MASK_SIZE - 1)
	var mc = clampi(int(floor((float(col) + 0.5) * MASK_SIZE / float(size))), 0, MASK_SIZE - 1)
	if shape_id.contains("@"):
		var vm = _variant_mask(shape_id)
		if vm.size() == MASK_SIZE * MASK_SIZE:
			return vm[mr * MASK_SIZE + mc] == 1
	if MASK_SHAPES.has(shape_id):
		var rows: Array = MASK_SHAPES[shape_id]
		return String(rows[mr])[mc] == "#"
	if is_generated(shape_id):
		# Generated shapes are drawn at the board's real grid size, so
		# they're read straight out with no rescaling.
		return _generated_mask(shape_id, size)[row * size + col] == 1
	return _legacy_contains(shape_id, size, col, row)


static func _legacy_contains(shape_id: String, size: int, col: int, row: int) -> bool:
	var center = (size - 1) / 2.0
	var dc = col - center
	var dr = row - center
	match shape_id:
		"ring_math":
			return col == 0 or col == size - 1 or row == 0 or row == size - 1
		"x_shape":
			var t = max(1.0, size / 6.0)
			return abs(col - row) <= t or abs((size - 1 - row) - col) <= t
		"checkerboard":
			return int(col + row) % 2 == 0
		"frame":
			return col <= 1 or row <= 1 or col >= size - 2 or row >= size - 2
		"octagon":
			var cut = max(1, int(round(size / 4.0)))
			var top_left = col < cut and row < cut
			var top_right = col >= size - cut and row < cut
			var bottom_left = col < cut and row >= size - cut
			var bottom_right = col >= size - cut and row >= size - cut
			return not (top_left or top_right or bottom_left or bottom_right)
		"inverse_triangle":
			var half_width2 = row / max(1.0, float(size - 1)) * center
			return abs(dc) <= half_width2
		"pyramid":
			var half_width3 = (size - 1 - row) / max(1.0, float(size - 1)) * center
			return abs(dc) <= half_width3
		_:
			return abs(dc) + abs(dr) <= center


# --- layers -----------------------------------------------------------
static var _layer_cache: Dictionary = {}

static func _layer_grid(shape_id: String, size: int, layer: int) -> PackedByteArray:
	var key = "%s|%d|%d" % [shape_id, size, layer]
	if _layer_cache.has(key):
		return _layer_cache[key]
	var grid = PackedByteArray()
	grid.resize(size * size)
	if layer <= 0:
		for row in range(size):
			for col in range(size):
				grid[row * size + col] = 1 if shape_contains_base(shape_id, size, col, row) else 0
	else:
		var prev = _layer_grid(shape_id, size, layer - 1)
		for row in range(size):
			for col in range(size):
				var keep = prev[row * size + col] == 1
				if keep:
					if col == 0 or col == size - 1 or row == 0 or row == size - 1:
						keep = false
					else:
						keep = prev[row * size + col - 1] == 1 \
							and prev[row * size + col + 1] == 1 \
							and prev[(row - 1) * size + col] == 1 \
							and prev[(row + 1) * size + col] == 1
				grid[row * size + col] = 1 if keep else 0
	_layer_cache[key] = grid
	return grid


static func shape_contains(shape_id: String, size: int, layer: int, col: int, row: int) -> bool:
	if size <= 0 or col < 0 or row < 0 or col >= size or row >= size:
		return false
	if layer < 0:
		return false
	return _layer_grid(shape_id, size, layer)[row * size + col] == 1

static func build_positions(shape_id: String, grid_size: int, layer_count: int, _organic_seed: int = 0) -> Array:
	var result = []
	for layer in range(max(layer_count, 1)):
		var layer_offset = layer * 0.5
		var any_in_layer = false
		for row in range(grid_size):
			for col in range(grid_size):
				if shape_contains(shape_id, grid_size, layer, col, row):
					any_in_layer = true
					result.append({"layer": layer, "col": float(col) + layer_offset, "row": float(row) + layer_offset})
		if not any_in_layer:
			break 
	return result

static func trim_to_cap(positions: Array, cap: int) -> Array:
	var target = min(positions.size(), cap)
	target -= target % 3
	if target >= positions.size():
		return positions
		
	var cx = 0.0
	var cy = 0.0
	for p in positions:
		cx += p["col"]
		cy += p["row"]
	cx /= float(positions.size())
	cy /= float(positions.size())
	var sorted_positions = positions.duplicate()
	sorted_positions.sort_custom(func(a, b):
		if a["layer"] != b["layer"]:
			return a["layer"] < b["layer"]
		var da = (a["col"] - cx) * (a["col"] - cx) + (a["row"] - cy) * (a["row"] - cy)
		var db = (b["col"] - cx) * (b["col"] - cx) + (b["row"] - cy) * (b["row"] - cy)
		return da < db
	)
	return sorted_positions.slice(0, target)


# --- STACKED LAYOUT (the real board generator) -----------------------

const STACK_DECAY := 0.62      # layer k budget = STACK_DECAY^k  (bigger = fatter upper layers)
const MIN_SUPPORT := 3         # preferred tiles required under an upper tile (1..4)
const MIN_SUPPORT_FLOOR := 2   # never go below this - 1 would fill holes / overhang corners
const CENTER_PULL := 0.45      # 0 = totally random stacking, bigger = tight central towers
const STACK_JITTER := 2.6      # randomness added to a candidate's score (in tiles)
const MAX_GRID := 14
const MAX_BOARD_GRID := 8
const MAX_EXTRA_LAYERS := 8     # how many layers may be added on top of the level's own count
const EXTRA_LAYER_DECAY := 0.9  # upper layers get fatter when layers were added (1.0 = all layers equal)

static var _stack_cache: Dictionary = {}

static func _base_cells(shape_id: String, grid_size: int) -> Array:
	var cells: Array = []
	for row in range(grid_size):
		for col in range(grid_size):
			if shape_contains_base(shape_id, grid_size, col, row):
				cells.append(Vector2i(col, row))
	return cells

static func _shrink_base(base: Array, max_cells: int) -> Array:
	if base.size() <= max_cells:
		return base
	var cx := 0.0
	var cy := 0.0
	for c in base:
		cx += float(c.x)
		cy += float(c.y)
	cx /= float(base.size())
	cy /= float(base.size())
	var sorted_cells = base.duplicate()
	sorted_cells.sort_custom(func(a, b):
		var da = (a.x - cx) * (a.x - cx) + (a.y - cy) * (a.y - cy)
		var db = (b.x - cx) * (b.x - cx) + (b.y - cy) * (b.y - cy)
		return da < db)
	return sorted_cells.slice(0, max_cells)


static func _stack_on_base(base: Array, target_tiles: int, layer_count: int, seed_val: int, decay: float = STACK_DECAY) -> Array:
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_val
	var weights: Array = []
	for k in range(layer_count):
		weights.append(pow(decay, k))

	var layers: Array = []     # per layer: Array of Vector2i (doubled coords), in pick order
	var l0: Array = []
	var cx := 0.0
	var cy := 0.0
	for cell in base:
		l0.append(Vector2i(cell.x * 2, cell.y * 2))
		cx += cell.x * 2.0
		cy += cell.y * 2.0
	cx /= float(max(base.size(), 1))
	cy /= float(max(base.size(), 1))
	layers.append(l0)

	var bmin_x := 1000000
	var bmax_x := -1000000
	var bmin_y := 1000000
	var bmax_y := -1000000
	for c0 in l0:
		bmin_x = mini(bmin_x, c0.x)
		bmax_x = maxi(bmax_x, c0.x)
		bmin_y = mini(bmin_y, c0.y)
		bmax_y = maxi(bmax_y, c0.y)

	var remaining = target_tiles - l0.size()
	for k in range(1, layer_count):
		if remaining <= 0:
			break
		var tail := 0.0
		for j in range(k, layer_count):
			tail += weights[j]
		var want = int(round(float(remaining) * weights[k] / tail))
		if k == layer_count - 1:
			want = remaining
		want = clampi(want, 1, remaining)

		# count how many tiles of the layer below support each spot
		var support: Dictionary = {}
		for t in layers[k - 1]:
			for d in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
				var pos: Vector2i = t + d
				support[pos] = int(support.get(pos, 0)) + 1

		var picked: Array = []
		var need_support = MIN_SUPPORT
		while picked.size() < want and need_support >= MIN_SUPPORT_FLOOR:
			var scored: Array = []
			for pos in support.keys():
				if int(support[pos]) < need_support:
					continue
				if pos.x < bmin_x or pos.x > bmax_x or pos.y < bmin_y or pos.y > bmax_y:
					continue
				if picked.has(pos):
					continue
				var dx = (float(pos.x) - cx) * 0.5
				var dy = (float(pos.y) - cy) * 0.5
				var score = sqrt(dx * dx + dy * dy) * CENTER_PULL + rng.randf() * STACK_JITTER
				scored.append([score, pos])
			scored.sort_custom(func(a, b): return a[0] < b[0])
			for item in scored:
				if picked.size() >= want:
					break
				picked.append(item[1])
			need_support -= 1
		if picked.is_empty():
			break
		layers.append(picked)
		remaining -= picked.size()

	var out: Array = []
	for k in range(layers.size()):
		for pos in layers[k]:
			out.append({"layer": k, "col": float(pos.x) * 0.5, "row": float(pos.y) * 0.5})
	# multiple of 3: drop the LAST picked tiles (top layer, farthest from the centre)
	while out.size() % 3 != 0:
		out.pop_back()
	return out

static func _build_stacked_once(shape_id: String, target_tiles: int, layer_count: int, seed_val: int, decay: float, max_grid: int) -> Dictionary:
	layer_count = max(layer_count, 1)
	var target = max(target_tiles - target_tiles % 3, 9)

	var share0 := 1.0
	var wsum := 0.0
	for k in range(layer_count):
		wsum += pow(decay, k)
	share0 = 1.0 / wsum
	var want0 = int(ceil(float(target) * share0))

	var best_grid = 7
	var best_positions: Array = []
	var best_score = -1
	for g in range(4, max_grid + 1):
		var base = _base_cells(shape_id, g)
		if base.size() < want0 and g < max_grid:
			continue
		# only a safety net now: keeps the silhouette's arms / corners
		base = _shrink_base(base, int(ceil(float(want0) * 1.7)))
		var positions = _stack_on_base(base, target, layer_count, seed_val, decay)
		# prefer: closest to the tile target, then more layers actually used
		var layers_used = 0
		for p in positions:
			layers_used = max(layers_used, int(p["layer"]) + 1)
		var score = min(positions.size(), target) * 10 + layers_used
		if score > best_score:
			best_score = score
			best_grid = g
			best_positions = positions
		if positions.size() >= target and layers_used >= min(layer_count, 2):
			break
	var used = 0
	for p in best_positions:
		used = max(used, int(p["layer"]) + 1)
	return {"grid_size": best_grid, "positions": best_positions, "layer_count": used}


static func build_stacked(shape_id: String, target_tiles: int, layer_count: int, seed_val: int) -> Dictionary:
	var key = "%s|%d|%d|%d" % [shape_id, target_tiles, layer_count, seed_val]
	if _stack_cache.has(key):
		return _stack_cache[key]
	var target = max(target_tiles - target_tiles % 3, 9)
	var best: Dictionary = {}
	for max_grid in range(MAX_BOARD_GRID, MAX_GRID + 1):
		var need_frac = clampf(0.92 - 0.1 * float(max_grid - MAX_BOARD_GRID), 0.6, 0.92)
		var good = int(float(target) * need_frac)
		good -= good % 3
		for extra in range(0, MAX_EXTRA_LAYERS + 1):
			var decay = STACK_DECAY if extra == 0 else EXTRA_LAYER_DECAY
			var res = _build_stacked_once(shape_id, target_tiles, max(layer_count, 1) + extra, seed_val, decay, max_grid)
			if best.is_empty() or res["positions"].size() > best["positions"].size():
				best = res
			if res["positions"].size() >= good:
				best = res
				break
		if best["positions"].size() >= good:
			break
	_stack_cache[key] = best
	return best


static func layout_for_shape(shape_id: String, target_tiles: int, layer_count: int, seed_val: int = 0) -> Dictionary:
	var s = seed_val if seed_val != 0 else (absi(shape_id.hash()) % 1000003) + 11
	var built = build_stacked(shape_id, target_tiles, layer_count, s)
	return {
		"grid_size": built["grid_size"],
		"layer_count": built.get("layer_count", layer_count),
		"shape_id": shape_id,
		"organic_seed": 0,
		"target_tiles": target_tiles,
		"positions": built["positions"],
	}

static func deal_types(positions: Array, type_count: int, seed_val: int, mix_window: int = 1) -> Array:
	var n = positions.size()
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_val
	var triple_types: Array = []
	for i in range(n / 3):
		triple_types.append(i % max(type_count, 1))
	for i in range(triple_types.size() - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var tmp = triple_types[i]
		triple_types[i] = triple_types[j]
		triple_types[j] = tmp

	var cover_count: Array = []
	var below_of: Array = []
	cover_count.resize(n)
	below_of.resize(n)
	for i in range(n):
		cover_count[i] = 0
		below_of[i] = []
	for i in range(n):
		for j in range(n):
			if i == j:
				continue
			# i sits above j
			if int(positions[i]["layer"]) > int(positions[j]["layer"]) \
					and absf(float(positions[i]["col"]) - float(positions[j]["col"])) < 1.0 \
					and absf(float(positions[i]["row"]) - float(positions[j]["row"])) < 1.0:
				below_of[i].append(j)
				cover_count[j] += 1

	var free: Array = []
	for i in range(n):
		if cover_count[i] == 0:
			free.append(i)

	# PASS 1: sirf removal ORDER nikalo (kaunsi tile kab free hoke nikal sakti hai)
	var order: Array = []
	while not free.is_empty():
		var pick = rng.randi_range(0, free.size() - 1)
		var tile: int = free[pick]
		free[pick] = free[free.size() - 1]
		free.pop_back()
		order.append(tile)
		for j in below_of[tile]:
			cover_count[j] -= 1
			if cover_count[j] == 0:
				free.append(j)

	# PASS 2: us order me types bikhero
	var result: Array = []
	result.resize(n)
	for i in range(n):
		result[i] = 0

	var w = clampi(mix_window, 1, 3)
	var triples = triple_types.size()
	var pos = 0
	var g = 0
	while g < triples:
		var count = mini(w, triples - g)
		var bag: Array = []
		for k in range(count):
			for _r in range(3):
				bag.append(triple_types[g + k])
		for i in range(bag.size() - 1, 0, -1):
			var j2 = rng.randi_range(0, i)
			var tmp2 = bag[i]
			bag[i] = bag[j2]
			bag[j2] = tmp2
		for t in bag:
			if pos < order.size():
				result[order[pos]] = t
				pos += 1
		g += count

	# agar n 3 ka multiple na ho to bachi tiles ko last type de do
	var fallback = triple_types[triples - 1] if triples > 0 else 0
	while pos < order.size():
		result[order[pos]] = fallback
		pos += 1
	return result


# Level ke hisaab se mixing: easy me kam, aage jaake zyada.
static func mix_for_level(level: int) -> int:
	if level <= 12:
		return 1
	elif level <= 30:
		return 2
	return 3
	
static func get_layout_for_level(level: int) -> Dictionary:
	return layout_for_shape(shape_for_level(level), target_tile_count(level), target_layer_count(level), level * 104729 + 17)
