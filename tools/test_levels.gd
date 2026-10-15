extends SceneTree
func _init():
	for lvl in [1,2,3,5,6,8,10,14,15,16,25,40,41,60,70,100,500,2600]:
		var lay = LevelShapes.get_layout_for_level(lvl)
		var pos: Array = lay["positions"]
		var per = {}
		for p in pos:
			per[p["layer"]] = int(per.get(p["layer"],0)) + 1
		var types = LevelShapes.deal_types(pos, 8, lvl)
		# free tiles at start
		var free = 0
		for i in range(pos.size()):
			var cov = false
			for j in range(pos.size()):
				if pos[j]["layer"] > pos[i]["layer"] and abs(pos[j]["col"]-pos[i]["col"])<1.0 and abs(pos[j]["row"]-pos[i]["row"])<1.0:
					cov = true
			if not cov: free += 1
		print("L%d shape=%s grid=%d target=%d total=%d layers=%s free=%d" % [lvl, lay["shape_id"], lay["grid_size"], LevelShapes.target_tile_count(lvl), pos.size(), str(per), free])
	quit()
