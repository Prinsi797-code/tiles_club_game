extends Node
# ============================================================================
# Analytics.gd  -  add as an Autoload named "Analytics"
#   Project -> Project Settings -> Autoload -> path=this file, name=Analytics
# ============================================================================
#
# One place for every Firebase event in the game.
#
# USAGE (from any script):
#   Analytics.screen("main_menu")
#   Analytics.track("shop_click")
#   Analytics.track("level_complete", {"level": 5, "seconds": 42})
#
# It auto-detects which Firebase plugin is installed:
#   1) godot-x/firebase            -> Engine singleton "GodotxFirebaseAnalytics"
#   2) Firebase Analytics Android  -> "FirebaseAnalytics" (singleton or autoload)
#   3) FrogSquare GodotFireBase    -> Engine singleton "FireBase"
# If none is found (editor / desktop) events are only printed to the Output
# panel, so the game never crashes because of analytics.
#
# FIREBASE RULES (the wrapper cleans these for you):
#   - event name: max 40 chars, letters / digits / "_" only, starts with a letter
#   - param value: String (max 100 chars), int or float. bool becomes 0 / 1
#   - max 25 params per event

const DEBUG_PRINT := true       # print every event in the Output panel
const MAX_QUEUE := 60           # events kept while the plugin is still starting

var _backend := ""
var _obj: Object = null
var _queue: Array = []


func _ready() -> void:
	_wait_for_plugin_then_flush()


# Native singletons can appear a few frames after startup (same race as
# AdMob on iOS), so poll for a while and then send anything queued.
func _wait_for_plugin_then_flush() -> void:
	var tries := 0
	while not _resolve() and tries < 300:
		tries += 1
		await get_tree().process_frame
	if _backend != "":
		print("[Analytics] backend = ", _backend)
		for e in _queue:
			_send(e["name"], e["params"])
		_queue.clear()


func _resolve() -> bool:
	if _backend != "":
		return true
	if Engine.has_singleton("GodotxFirebaseAnalytics"):
		_obj = Engine.get_singleton("GodotxFirebaseAnalytics")
		_backend = "godotx"
	elif Engine.has_singleton("FirebaseAnalytics"):
		_obj = Engine.get_singleton("FirebaseAnalytics")
		_backend = "camel"
	elif get_node_or_null("/root/FirebaseAnalytics") != null:
		_obj = get_node("/root/FirebaseAnalytics")
		_backend = "camel"
	elif Engine.has_singleton("FireBase"):
		_obj = Engine.get_singleton("FireBase")
		_backend = "frog"
	return _backend != ""


# ----------------------------------------------------------------------
# Public API
# ----------------------------------------------------------------------
func track(event_name: String, params: Dictionary = {}) -> void:
	var n := _clean_name(event_name)
	var p := _clean_params(params)
	if DEBUG_PRINT:
		print("[Analytics] ", n, " ", p)
	if not _resolve():
		if _queue.size() < MAX_QUEUE:
			_queue.append({"name": n, "params": p})
		return
	_send(n, p)


# Call once when a screen / popup opens. Godot is a single-activity app, so
# Firebase cannot detect screens by itself - this logs the standard
# "screen_view" event manually.
func screen(screen_name: String) -> void:
	if _resolve() and _backend == "frog" and _obj.has_method("setScreenName"):
		_obj.setScreenName(screen_name)
	track("screen_view", {
		"firebase_screen": screen_name,
		"firebase_screen_class": screen_name,
	})


# ----------------------------------------------------------------------
# Internals
# ----------------------------------------------------------------------
func _send(n: String, p: Dictionary) -> void:
	match _backend:
		"godotx":
			_obj.log_event(n, JSON.stringify(p))
		"camel":
			_obj.logEvent(n, p)
		"frog":
			_obj.send_events(n, p)


func _clean_name(s: String) -> String:
	var out := ""
	for i in range(s.length()):
		var ch := s[i]
		var ok := (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_"
		out += ch if ok else "_"
	if out == "" or not ((out[0] >= "a" and out[0] <= "z") or (out[0] >= "A" and out[0] <= "Z")):
		out = "e_" + out
	return out.substr(0, 40)


func _clean_params(params: Dictionary) -> Dictionary:
	var out := {}
	for k in params.keys():
		if out.size() >= 25:
			break
		var key := _clean_name(str(k)).substr(0, 40)
		var v = params[k]
		match typeof(v):
			TYPE_INT, TYPE_FLOAT:
				out[key] = v
			TYPE_BOOL:
				out[key] = 1 if v else 0
			_:
				out[key] = str(v).substr(0, 100)
	return out
