class_name BlastShapes
extends RefCounted
# '#' = tile, '.' = khali. Har shape ki sab rows same width ki honi chahiye.

const SHAPES := {
	"rect5x6": [
		"#####", "#####", "#####", "#####", "#####", "#####",
	],
	"rect5x8": [
		"#####", "#####", "#####", "#####", "#####", "#####", "#####", "#####",
	],
	"diamond": [
		"..#..", ".###.", "#####", "#####", "#####", "#####", ".###.", "..#..",
	],
	"pyramid": [
		"...#...", "..###..", ".#####.", "#######", "#######", "#######",
	],
	"heart": [
		".##.##.", "#######", "#######", "#######", ".#####.", "..###..", "...#...",
	],
	"cross": [
		"..###..", "..###..", "#######", "#######", "#######", "..###..", "..###..", "..###..",
	],
	"ring": [
		"#####", "#...#", "#...#", "#...#", "#...#", "#...#", "#...#", "#####",
	],
	"hourglass": [
		"#####", "#####", ".###.", "..#..", "..#..", ".###.", "#####", "#####",
	],
}

const TIERS := [
	{"name": "easy",   "max_level": 5,   "shapes": ["rect5x6", "rect5x8"],
		"types": 5, "time": 150.0, "refill": 80.0},
	{"name": "medium", "max_level": 20,  "shapes": ["diamond", "pyramid", "heart", "cross"],
		"types": 7, "time": 120.0, "refill": 60.0},
	{"name": "hard",   "max_level": 9999, "shapes": ["ring", "hourglass", "heart", "cross", "pyramid"],
		"types": 9, "time": 100.0, "refill": 45.0},
]


static func get_layout(level: int) -> Dictionary:
	var tier: Dictionary = TIERS[TIERS.size() - 1]
	var prev_max := 0
	for t in TIERS:
		if level <= int(t["max_level"]):
			tier = t
			break
		prev_max = int(t["max_level"])
	var shapes: Array = tier["shapes"]
	var idx := (level - prev_max - 1) % shapes.size()
	var shape_id: String = shapes[idx]
	var rows: Array = SHAPES[shape_id]

	var cells: Array = []
	for r in range(rows.size()):
		var line: String = rows[r]
		for c in range(line.length()):
			if line[c] == "#":
				cells.append(Vector2i(c, r))
	if cells.size() % 2 == 1:
		cells.pop_back()

	return {
		"shape_id": shape_id,
		"tier": tier["name"],
		"cols": String(rows[0]).length(),
		"rows": rows.size(),
		"cells": cells,
		"types": int(tier["types"]),
		"time": float(tier["time"]),
		"refill_sec": float(tier["refill"]),
	}
