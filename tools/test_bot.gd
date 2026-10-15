extends SceneTree
func play(pos: Array, types: Array, rng: RandomNumberGenerator) -> bool:
	var n = pos.size()
	var alive = []
	for i in range(n): alive.append(true)
	var tray: Array = []
	var left = n
	while left > 0:
		var free = []
		for i in range(n):
			if not alive[i]: continue
			var cov = false
			for j in range(n):
				if alive[j] and pos[j]["layer"] > pos[i]["layer"] and abs(pos[j]["col"]-pos[i]["col"])<1.0 and abs(pos[j]["row"]-pos[i]["row"])<1.0:
					cov = true; break
			if not cov: free.append(i)
		# greedy bot: prefer type already in tray (most copies), else random
		var best = -1; var best_s = -1.0
		for i in free:
			var c = 0
			for t in tray:
				if t == types[i]: c += 1
			var s = c * 10.0 + rng.randf() * 3.0
			if s > best_s: best_s = s; best = i
		alive[best] = false; left -= 1
		tray.append(types[best])
		var cnt = 0
		for t in tray:
			if t == types[best]: cnt += 1
		if cnt >= 3:
			var rem = 3
			var nt = []
			for t in tray:
				if t == types[best] and rem > 0: rem -= 1
				else: nt.append(t)
			tray = nt
		if tray.size() >= 7: return false
	return true
func _init():
	var rng = RandomNumberGenerator.new(); rng.seed = 5
	for lvl in [1,5,10,20,40,60,100,300]:
		var lay = LevelShapes.get_layout_for_level(lvl)
		var wins = 0
		for k in range(60):
			var types = LevelShapes.deal_types(lay["positions"], 8, rng.randi())
			if play(lay["positions"], types, rng): wins += 1
		print("L%d tiles=%d greedy-bot win rate %d/60" % [lvl, lay["positions"].size(), wins])
	quit()
