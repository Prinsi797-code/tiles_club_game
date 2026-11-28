class_name SkyScene
extends RefCounted
# Sky color + 2 clouds (left / right) + small birds flying right->left + bottom scenery.
# Usage:  SkyScene.build(self, "splash")   # Loading / MainMenu
#         SkyScene.build(self, "main")     # Play screen (tiles wali scenery)
#         SkyScene.build(self, "splash", false)   # MainMenu (birds nahi)
#
# Images in:  res://images/home/
#   splash.png, main.png, left.png, right.png, bord1.png ... bord6.png

const DIR := "res://images/home/"

# Scenery (neeche ki image) ka size/position.
# scale  = screen width ka kitna guna (1.0 = poori width, bada = zoom + sides se cut)
# bleed  = image ki height ka kitna hissa screen ke NEECHE nikla rahe (tiles cut dikhane ke liye)
const SCENERY_SCALE := {"splash": 1.0, "main": 1.28}
const SCENERY_BLEED := {"splash": 0.0, "main": 0.06}

# Sky colors (top -> horizon).
const SKY_TOP := Color("2EA6F7")
const SKY_MID := Color("6FCBFB")
const SKY_LOW := Color("BDEBFD")

# Clouds: sirf 2. Cut (flat) edge screen ke bahar rehta hai.
# width_frac = screen width ka kitna hissa, y = screen height ka fraction.
const CLOUD_LEFT_W := 0.28
const CLOUD_LEFT_Y := 0.17
const CLOUD_RIGHT_W := 0.22
const CLOUD_RIGHT_Y := 0.43
const CLOUD_OVERHANG := 14.0     # cut edge itna screen ke bahar
const CLOUD_SWAY := 10.0         # halka hilna (px)
# Agar cut edge galat side dikhe to ye flip badal do:
const CLOUD_LEFT_FLIP := true
const CLOUD_RIGHT_FLIP := true

# Birds ek jhund (flock) mein: sabki speed same hai, isliye hamesha paas-paas rehte hain.
# [image, y (0..1 of height), width_frac (of screen width), seconds right->left, start progress 0..1, bob px]
# Jhund ko aur paas lana ho to start progress ke numbers ek-dusre ke kareeb karo,
# y ke numbers kam failao.
const FLOCK_SECONDS := 36.0
const BIRDS := [
	["bord1.png", 0.100, 0.050, FLOCK_SECONDS, 0.46, 5.0],
	["bord2.png", 0.125, 0.030, FLOCK_SECONDS, 0.40, 4.0],
	["bord3.png", 0.085, 0.060, FLOCK_SECONDS, 0.34, 5.0],
	["bord4.png", 0.115, 0.056, FLOCK_SECONDS, 0.28, 5.0],
	["bord5.png", 0.095, 0.060, FLOCK_SECONDS, 0.22, 4.0],
	["bord6.png", 0.130, 0.052, FLOCK_SECONDS, 0.17, 5.0],
]


static func build(parent: Control, scenery: String = "splash", with_birds: bool = true) -> void:
	var sz: Vector2 = parent.size
	if sz.x <= 0.0 or sz.y <= 0.0:
		sz = parent.get_viewport_rect().size
	var vw := sz.x
	var vh := sz.y

	_add_sky(parent)

	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.clip_contents = true
	parent.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_add_cloud(layer, "left.png", true, vw, vh)
	_add_cloud(layer, "right.png", false, vw, vh)
	if with_birds:
		for b in BIRDS:
			_add_bird(layer, b[0], vw, vh, b[1], b[2], b[3], b[4], b[5])

	_add_scenery(parent, scenery, vw, vh)


static func _add_sky(parent: Control) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 0.85])
	g.colors = PackedColorArray([SKY_TOP, SKY_MID, SKY_LOW])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 8
	gt.height = 256
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var sky := TextureRect.new()
	sky.texture = gt
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func _add_scenery(parent: Control, kind: String, vw: float, vh: float) -> void:
	var path := DIR + kind + ".png"
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	var w: float = vw * float(SCENERY_SCALE.get(kind, 1.0))
	var h: float = w * float(tex.get_height()) / maxf(float(tex.get_width()), 1.0)
	var bleed: float = h * float(SCENERY_BLEED.get(kind, 0.0))
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size = Vector2(w, h)
	tr.position = Vector2((vw - w) / 2.0, vh - h + bleed)
	parent.add_child(tr)


static func _add_cloud(layer: Control, file: String, is_left: bool, vw: float, vh: float) -> void:
	var path := DIR + file
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	var w := vw * (CLOUD_LEFT_W if is_left else CLOUD_RIGHT_W)
	var h := w * float(tex.get_height()) / maxf(float(tex.get_width()), 1.0)
	var n := TextureRect.new()
	n.texture = tex
	n.flip_h = CLOUD_LEFT_FLIP if is_left else CLOUD_RIGHT_FLIP
	n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	n.stretch_mode = TextureRect.STRETCH_SCALE
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.size = Vector2(w, h)
	var y := vh * (CLOUD_LEFT_Y if is_left else CLOUD_RIGHT_Y)
	# cut edge screen ke bahar; sway se bhi andar na aaye isliye overhang > sway
	var x := (-CLOUD_OVERHANG) if is_left else (vw - w + CLOUD_OVERHANG)
	n.position = Vector2(x, y)
	layer.add_child(n)

	var t := n.create_tween().set_loops()
	t.tween_property(n, "position:x", x + CLOUD_SWAY, 4.0).set_trans(Tween.TRANS_SINE)
	t.tween_property(n, "position:x", x, 4.0).set_trans(Tween.TRANS_SINE)


static func _add_bird(layer: Control, file: String, vw: float, vh: float,
		y_frac: float, w_frac: float, dur: float, start_f: float, bob: float) -> void:
	var path := DIR + file
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	var w := vw * w_frac
	var h := w * float(tex.get_height()) / maxf(float(tex.get_width()), 1.0)
	var n := TextureRect.new()
	n.texture = tex
	n.flip_h = true                    # left ki taraf ud rahe hain
	n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	n.stretch_mode = TextureRect.STRETCH_SCALE
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.size = Vector2(w, h)
	var y := vh * y_frac
	n.position = Vector2(vw, y)
	layer.add_child(n)

	# right -> left
	var x0 := vw
	var x1 := -w
	var step := func(f: float): n.position.x = lerpf(x0, x1, f)
	step.call(start_f)
	var t := n.create_tween()
	t.tween_method(step, start_f, 1.0, dur * (1.0 - start_f))
	t.finished.connect(func():
		if not is_instance_valid(n):
			return
		var lp := n.create_tween().set_loops()
		lp.tween_method(step, 0.0, 1.0, dur)
	)

	if bob > 0.0:
		var bt := n.create_tween().set_loops()
		bt.tween_property(n, "position:y", y - bob, 0.9).set_trans(Tween.TRANS_SINE)
		bt.tween_property(n, "position:y", y + bob, 0.9).set_trans(Tween.TRANS_SINE)
