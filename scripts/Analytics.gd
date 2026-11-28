extends Node
# ============================================================================
# Analytics.gd  -  add as an Autoload named "Analytics"
#   Project -> Project Settings -> Autoload -> path=this file, name=Analytics
#
# Firebase (Godotx) ko yahi initialize karta hai:
#   Core.initialize() -> core_initialized -> Analytics.initialize() + Crashlytics.initialize()
#   -> initialized hone ke baad collection ENABLE hota hai (Privacy-safe defaults ON hone par
#      collection band rehta hai, isliye ye zaroori hai) -> queue ke events bhej diye jaate hain.
# ============================================================================

const DEBUG_PRINT := true
const MAX_QUEUE := 60

# Agar tumhare app me consent popup hai to ise false rakho aur
# consent milne par Analytics.set_consent(true) call karo.
const AUTO_ENABLE_COLLECTION := true

var _backend := ""
var _obj: Object = null          # Analytics singleton
var _core: Object = null         # Core singleton
var _crash: Object = null        # Crashlytics singleton
var _ready_to_send := false
var _crash_ready := false
var _queue: Array = []


func _ready() -> void:
	_boot()


# iOS par native plugin singleton kabhi kabhi _ready() ke baad register hota hai,
# isliye kuch frames tak intezaar karte hain (AdManager me bhi yahi hota hai).
func _boot() -> void:
	var tries := 0
	while not Engine.has_singleton("GodotxFirebaseCore") and tries < 300:
		tries += 1
		await get_tree().process_frame
	if Engine.has_singleton("GodotxFirebaseCore"):
		print("[Analytics] GodotxFirebaseCore found after ", tries, " frame(s)")
		_start_godotx()
	else:
		print("[Analytics] GodotxFirebaseCore NOT found (plugin build me nahi hai / editor)")
		_wait_for_plugin_then_flush()


# ----------------------------------------------------------------------
# Godotx Firebase init
# ----------------------------------------------------------------------
func _start_godotx() -> void:
	_backend = "godotx"
	_core = Engine.get_singleton("GodotxFirebaseCore")
	if Engine.has_singleton("GodotxFirebaseAnalytics"):
		_obj = Engine.get_singleton("GodotxFirebaseAnalytics")
		_obj.analytics_initialized.connect(_on_analytics_initialized)
	if Engine.has_singleton("GodotxFirebaseCrashlytics"):
		_crash = Engine.get_singleton("GodotxFirebaseCrashlytics")
		_crash.crashlytics_initialized.connect(_on_crashlytics_initialized)
	_core.core_initialized.connect(_on_core_initialized)
	print("[Analytics] Firebase Core initialize()")
	_core.initialize()


func _on_core_initialized(success: bool) -> void:
	print("[Analytics] Core initialized: ", success)
	if not success:
		push_warning("[Analytics] Firebase Core init FAILED - GoogleService-Info.plist / bundle id check karo")
		return
	if _crash:
		_crash.initialize()
	if _obj:
		_obj.initialize()
		# Safety: agar analytics_initialized signal kabhi na aaye to warning dikhao
		get_tree().create_timer(10.0).timeout.connect(func():
			if not _ready_to_send:
				push_warning("[Analytics] 10 sec ho gaye par Analytics initialized nahi hua")
		)


func _on_analytics_initialized(success: bool) -> void:
	print("[Analytics] Analytics initialized: ", success)
	if not success:
		return
	if AUTO_ENABLE_COLLECTION:
		set_consent(true)
	_ready_to_send = true
	for e in _queue:
		_send(e["name"], e["params"])
	_queue.clear()


func _on_crashlytics_initialized(success: bool) -> void:
	print("[Analytics] Crashlytics initialized: ", success)
	if not success:
		return
	_crash_ready = true
	if AUTO_ENABLE_COLLECTION:
		_crash.set_crashlytics_collection_enabled(true)
	_crash.log_message("Crashlytics ready")


# Consent popup se call karo: Analytics.set_consent(true/false)
func set_consent(granted: bool) -> void:
	if _backend != "godotx":
		return
	var state := "granted" if granted else "denied"
	if _obj:
		_obj.set_consent({
			"analytics_storage": state,
			"ad_storage": state,
			"ad_user_data": state,
			"ad_personalization": state,
		})
		_obj.set_analytics_collection_enabled(granted)
	if _crash and _crash_ready:
		_crash.set_crashlytics_collection_enabled(granted)


# Dusri scripts ko Crashlytics chahiye ho (null ho sakta hai: editor / init se pehle)
func get_crashlytics() -> Object:
	return _crash if _crash_ready else null


# ----------------------------------------------------------------------
# Other (non-godotx) plugins: purana tarika
# ----------------------------------------------------------------------
func _wait_for_plugin_then_flush() -> void:
	var tries := 0
	while not _resolve() and tries < 300:
		tries += 1
		await get_tree().process_frame
	if _backend != "":
		print("[Analytics] backend = ", _backend)
		_ready_to_send = true
		for e in _queue:
			_send(e["name"], e["params"])
		_queue.clear()


func _resolve() -> bool:
	if _backend != "":
		return true
	if Engine.has_singleton("FirebaseAnalytics"):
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
	if not _ready_to_send:
		if _queue.size() < MAX_QUEUE:
			_queue.append({"name": n, "params": p})
		return
	_send(n, p)


func screen(screen_name: String) -> void:
	if _backend == "frog" and _obj != null and _obj.has_method("setScreenName"):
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
			# Plugin README me params Dictionary (string values) ke roop me jaate hain.
			var sp := {}
			for k in p.keys():
				sp[k] = str(p[k])
			_obj.log_event(n, sp)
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
