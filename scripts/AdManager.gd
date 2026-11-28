extends Node
# ============================================================================
# AdManager.gd  -  Autoload named "AdManager"
# ============================================================================
# Firebase Remote Config folders:
#   common : common_show_banner / common_show_inter
#            common_native_preload_id, common_banner_preload_id, common_banner_id
#            common_inter_preload_id,  common_inter_id
#   main   : main_show_banner / main_show_appopen
#            main_native_preload_id, main_banner_preload_id, main_banner_id
#            main_appopen_id
#   sub    : sub_show_banner / sub_show_inter_on_back
#            sub_banner_preload_id, sub_banner_id
#            sub_inter_preload_id, sub_inter_id
#            sub_back/magic/shuffle_reward_id + sub_show_*_reward
#   challenge_complete : challenge_reward_flag / challenge_reward_id
#
# BANNER LOGIC:
#   <scope>_show_banner == false -> kuch bhi load nahi hoga
#   1) banner_preload_id  2) banner_id (fallback)
#   (native abhi band hai: ALLOW_NATIVE = false)
#
# INTERSTITIAL LOGIC (scope-wise):
#   common: flag common_show_inter,      ids common_inter_preload_id -> common_inter_id
#   sub   : flag sub_show_inter_on_back, ids sub_inter_preload_id    -> sub_inter_id
#
# USAGE:
#   AdManager.show_banner("common")            # Leaderboard / Profile / Shop / Chapters
#   AdManager.show_level_banner_if_enabled()   # GameScreen (sub keys)
#   AdManager.hide_banner()
#   AdManager.show_interstitial_common(func(): ...)   # common back
#   AdManager.show_interstitial("sub", func(): ...)   # GameScreen back
#   AdManager.show_rewarded(RemoteConfig.get_id("sub_back_reward_id"), func(earned): ...)
# ============================================================================

@onready var admob: Admob = get_node_or_null("Admob") as Admob

const LOAD_TIMEOUT := 10.0
const AD_MAX_AGE_SEC := 3000.0        # rewarded / inter ~1 ghante me expire
const APPOPEN_MAX_AGE_SEC := 10000.0  # app open ~4 ghante
const APPOPEN_MIN_BG_MS := 1000       # itni der background rahe tabhi app open
const BANNER_ANCHOR_SAFE_AREA := false   # false = banner screen ke bilkul neeche chipakta hai

const ALLOW_NATIVE := false                 # pehle false tha
const NATIVE_SCOPES := ["main"]            # sirf main me native try hoga
const NATIVE_H := 100.0                    # native ad ki height (viewport px). Choti: 90, badi: 130
const NATIVE_BOTTOM_MARGIN := 0.0          # neeche se gap (home indicator se bachne ke liye badhao)

var _native_layer: CanvasLayer
var _native_host: Control

var _initialized := false
var _pending_reward_callback: Callable = Callable()
var _block_appopen_until_ms := 0      # fullscreen ad ke aas-paas app open nahi dikhana
var _paused_at_ms := 0
const APPOPEN_COLD_START_GRACE_MS := 8000   # app start ke itne ms tak app open nahi
var _started_at_ms := 0
var _went_background := false               # sirf real background par true
var _suppress_appopen_until_ms := 0   # permission dialog ke aas-paas app open nahi
# ----------------------------------------------------------------------
# Banner scopes -> Remote Config keys
# ----------------------------------------------------------------------
const BANNER_CFG := {
	"common": {"flag": "common_show_banner", "native": "common_native_preload_id",
			"preload": "common_banner_preload_id", "final": "common_banner_id"},
	"main": {"flag": "main_show_banner", "native": "main_native_preload_id",
			"preload": "main_banner_preload_id", "final": "main_banner_id"},
	"sub": {"flag": "sub_show_banner", "native": "sub_native_preload_id",
			"preload": "sub_banner_preload_id", "final": "sub_banner_id"},
	"level": {"flag": "sub_show_banner", "native": "sub_native_preload_id",
			"preload": "sub_banner_preload_id", "final": "sub_banner_id"},
}
const PRELOAD_BANNER_SCOPES := ["main", "common", "sub"]

# ----------------------------------------------------------------------
# Interstitial scopes -> Remote Config keys
# ----------------------------------------------------------------------
const INTER_CFG := {
	"common": {"flag": "common_show_inter",
			"preload": "common_inter_preload_id", "final": "common_inter_id"},
	"sub": {"flag": "sub_show_inter_on_back",
			"preload": "sub_inter_preload_id", "final": "sub_inter_id"},
}

var _inter_ads := {}            # scope -> {"id": ad_id, "t": unix_time}
var _inter_loading_scope := {}  # scope -> bool
var _inter_done_cb: Callable = Callable()

var _slots := {}              # scope -> {"kind": "banner"/"native", "id": ad_id}
var _slot_loading := {}       # scope -> bool
var _banner_wanted := {}      # scope -> bool (abhi screen par chahiye)
var _banner_container := {}   # scope -> Control (native attach ke liye)
var _active_scope := ""       # jo abhi screen par dikh raha hai

# ----------------------------------------------------------------------
# Generic serial loader (har kind ke liye ek time par ek hi load)
# ----------------------------------------------------------------------
var _kq := {"banner": [], "native": [], "inter": [], "appopen": []}
var _kcur := {"banner": null, "native": null, "inter": null, "appopen": null}
var _ktoken := {"banner": 0, "native": 0, "inter": 0, "appopen": 0}


func _make_native_host() -> void:
	_native_layer = CanvasLayer.new()
	_native_layer.layer = 90
	add_child(_native_layer)
	_native_host = Control.new()
	_native_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_native_layer.add_child(_native_host)
	_layout_native_host()

func _layout_native_host() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_native_host.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_native_host.size = Vector2(vp.x, NATIVE_H)
	_native_host.position = Vector2(0.0, vp.y - NATIVE_H - NATIVE_BOTTOM_MARGIN)
	
	
	# Permission / ATT / notification dialog dikhane se PEHLE call karo
func suppress_appopen(seconds: float = 60.0) -> void:
	_suppress_appopen_until_ms = Time.get_ticks_msec() + int(seconds * 1000.0)
	_paused_at_ms = 0
	_went_background = false

# Dialog band hone ke baad call karo
func release_appopen_suppress() -> void:
	# resume notification baad me aata hai, isliye thoda buffer
	_suppress_appopen_until_ms = Time.get_ticks_msec() + 1500
	_paused_at_ms = 0
	_went_background = false
	
func _ready() -> void:
	_started_at_ms = Time.get_ticks_msec()
	_make_native_host()
	if admob == null:
		push_warning("AdManager: no 'Admob' child node found. Add the Admob addon node under this autoload before ads will work.")
		return
	print("[AdManager] found Admob node, waiting for native plugin singleton...")
	admob.initialization_completed.connect(func(status):
		_initialized = true
		print("[AdManager] initialization_completed fired! status = ", status)
		_preload_everything()
	)
	# Rewarded
	admob.rewarded_ad_loaded.connect(_on_rewarded_loaded)
	admob.rewarded_ad_failed_to_load.connect(_on_rewarded_failed)
	admob.rewarded_ad_user_earned_reward.connect(_on_reward_earned)
	_connect_if("rewarded_ad_dismissed_full_screen_content", _on_rewarded_dismissed)
	# Banner / Native
	admob.banner_ad_loaded.connect(func(info, _r): _kdone("banner", true, str(info.get_ad_id())))
	admob.banner_ad_failed_to_load.connect(func(_i, err):
		push_warning("AdManager: banner failed - %s" % str(err))
		_kdone("banner", false, ""))
	admob.native_ad_loaded.connect(func(info, _r): _kdone("native", true, str(info.get_ad_id())))
	admob.native_ad_failed_to_load.connect(func(_i, err):
		push_warning("AdManager: native failed - %s" % str(err))
		_kdone("native", false, ""))
	# Interstitial
	_connect_if("interstitial_ad_loaded", func(info, _r): _kdone("inter", true, str(info.get_ad_id())))
	_connect_if("interstitial_ad_failed_to_load", func(_i, e):
		push_warning("AdManager: inter failed - %s" % str(e))
		_kdone("inter", false, ""))
	_connect_if("interstitial_ad_dismissed_full_screen_content", func(_i): _on_inter_closed())
	_connect_if("interstitial_ad_failed_to_show_full_screen_content", func(_i, _e): _on_inter_closed())
	# App open
	_connect_if("app_open_ad_loaded", func(info, _r): _kdone("appopen", true, str(info.get_ad_id())))
	_connect_if("app_open_ad_failed_to_load", func(_i, _e): _kdone("appopen", false, ""))
	_connect_if("app_open_ad_dismissed_full_screen_content", func(_i): _on_appopen_closed())
	_connect_if("app_open_ad_failed_to_show_full_screen_content", func(_i, _e): _on_appopen_closed())

	# Firebase ke asli ad unit IDs aate hi dobara preload
	var rc = get_node_or_null("/root/RemoteConfig")
	if rc and rc.has_signal("config_ready"):
		rc.config_ready.connect(_preload_everything)
	_wait_for_plugin_then_initialize()

func _ads_blocked() -> bool:
	return GameData.ads_removed == true
	
func _connect_if(sig: String, callable: Callable) -> void:
	if admob.has_signal(sig):
		admob.connect(sig, callable)
	else:
		push_warning("AdManager: Admob plugin has no signal '%s' (plugin version check karo)" % sig)


# iOS par native "AdmobPlugin" singleton thodi der baad register hota hai.
func _wait_for_plugin_then_initialize() -> void:
	var attempts := 0
	while not Engine.has_singleton("AdmobPlugin") and attempts < 300:
		attempts += 1
		await get_tree().process_frame
	if not Engine.has_singleton("AdmobPlugin"):
		push_warning("AdManager: AdmobPlugin singleton never appeared after %d frames." % attempts)
		return
	admob._update_plugin()
	print("[AdManager] plugin singleton found after %d frame(s), calling initialize()..." % attempts)
	admob.initialize()


func _preload_everything() -> void:
	if not _initialized:
		return
	preload_game_screen_ads()
	for s in INTER_CFG.keys():
		preload_interstitial(s)
	preload_appopen()
	for scope in PRELOAD_BANNER_SCOPES:
		_load_slot(scope)
	# Jo scope init se pehle maanga gaya tha (e.g. level)
	for scope in _banner_wanted.keys():
		if _banner_wanted[scope]:
			_load_slot(scope)


func _enqueue(kind: String, unit: String, cb: Callable) -> void:
	_kq[kind].append({"unit": unit, "cb": cb})
	_kpump(kind)


func _kpump(kind: String) -> void:
	if _kcur[kind] != null or _kq[kind].is_empty() or not _initialized or admob == null:
		return
	var job: Dictionary = _kq[kind].pop_front()
	_kcur[kind] = job
	_ktoken[kind] += 1
	var token: int = _ktoken[kind]
	var request := LoadAdRequest.new()
	request.set_ad_unit_id(job["unit"])
	print("[AdManager] load ", kind, " unit=", job["unit"])
	match kind:
		"banner":
			request.set_ad_size(LoadAdRequest.RequestedAdSize.ADAPTIVE)
			request.set_ad_position(LoadAdRequest.AdPosition.BOTTOM)
			request.set_anchor_to_safe_area(BANNER_ANCHOR_SAFE_AREA)
			admob.load_banner_ad(request)
		"native":
			admob.load_native_ad(request)
		"inter":
			admob.load_interstitial_ad(request)
		"appopen":
			admob.load_app_open_ad(request)
	get_tree().create_timer(LOAD_TIMEOUT).timeout.connect(func():
		if _ktoken[kind] == token and _kcur[kind] != null:
			_kdone(kind, false, "")   # timeout
	)

func _kdone(kind: String, ok: bool, ad_id: String) -> void:
	var job = _kcur[kind]
	if job == null:
		return   # timeout ke baad late aaya
	_kcur[kind] = null
	_ktoken[kind] += 1
	(job["cb"] as Callable).call(ok, ad_id)
	_kpump(kind)

func _run_chain(steps: Array, cb: Callable, idx: int = 0) -> void:
	if idx >= steps.size():
		cb.call(false, "", "")
		return
	var step: Dictionary = steps[idx]
	_enqueue(step["k"], step["u"], func(ok: bool, ad_id: String):
		if ok:
			cb.call(true, step["k"], ad_id)
		else:
			print("[AdManager] ", step["k"], " ", step["u"], " failed -> next fallback")
			_run_chain(steps, cb, idx + 1)
	)


# Remote Config keys se steps banao (khali / duplicate ids hata do)
func _make_steps(order: Array) -> Array:
	var steps := []
	var seen := {}
	for o in order:
		var unit: String = RemoteConfig.get_id(o[1])
		var sig: String = o[0] + "|" + unit
		if unit == "" or seen.has(sig):
			continue
		seen[sig] = true
		steps.append({"k": o[0], "u": unit})
	return steps


# ----------------------------------------------------------------------
# Banner  (banner_preload -> banner)
# ----------------------------------------------------------------------
func _load_slot(scope: String) -> void:
	if _ads_blocked():
		return
	if admob == null or not _initialized or not BANNER_CFG.has(scope):
		return
	var cfg: Dictionary = BANNER_CFG[scope]
	if not RemoteConfig.get_flag(cfg["flag"]):
		return   # flag false: kuch bhi load nahi
	if _slots.has(scope) or _slot_loading.get(scope, false):
		return
	var use_native: bool = ALLOW_NATIVE and NATIVE_SCOPES.has(scope)
	var order := []
	if use_native:
		order.append(["native", cfg["native"]])
	order.append(["banner", cfg["preload"]])
	order.append(["banner", cfg["final"]])
	var steps := _make_steps(order)
	if steps.is_empty():
		return
	_slot_loading[scope] = true
	_run_chain(steps, func(ok: bool, kind: String, ad_id: String):
		_slot_loading[scope] = false
		if not ok:
			push_warning("AdManager: '%s' ke saare banner/native fallback fail hue" % scope)
			return
		print("[AdManager] slot '", scope, "' ready via ", kind, " id=", ad_id)
		_slots[scope] = {"kind": kind, "id": ad_id}
		if _banner_wanted.get(scope, false):
			_display_slot(scope)
	)


func show_banner(scope: String, container: Control = null) -> void:
	if _ads_blocked():
		hide_banner()
		return
	if not BANNER_CFG.has(scope):
		return
	var cfg: Dictionary = BANNER_CFG[scope]
	print("[AdManager] show_banner scope=", scope,
		" admob=", admob != null,
		" init=", _initialized,
		" flag=", RemoteConfig.get_flag(cfg["flag"]),
		" banner_id=", RemoteConfig.get_id(cfg["final"]))
	if admob == null:
		return
	if not RemoteConfig.get_flag(cfg["flag"]):
		return
	if _active_scope != "" and _active_scope != scope:
		hide_banner()
	_banner_wanted[scope] = true
	_banner_container[scope] = container
	if _slots.has(scope):
		_display_slot(scope)
		return
	_load_slot(scope)


func _display_slot(scope: String) -> void:
	if not _slots.has(scope):
		return
	var slot: Dictionary = _slots[scope]
	if slot["kind"] == "banner":
		admob.show_banner_ad(slot["id"])
		_active_scope = scope
		return
	# native: pehle host ko bottom me set karo, layout settle hone do, phir attach
	var container = _banner_container.get(scope)
	if not is_instance_valid(container):
		container = _native_host
		_layout_native_host()
	await get_tree().process_frame
	await get_tree().process_frame
	# is bich screen badal gayi ho to ad mat dikhao
	if not _slots.has(scope) or not _banner_wanted.get(scope, false):
		return
	print("[AdManager] native host rect = ", container.get_global_rect(), " viewport = ", get_viewport().get_visible_rect().size)
	print("[AdManager] window = ", DisplayServer.window_get_size(), " vp = ", get_viewport().get_visible_rect().size)
	admob.attach_native_ad_to_control(slot["id"], container)
	admob.show_native_ad(slot["id"])
	_active_scope = scope

func hide_banner(scope: String = "") -> void:
	if scope == "":
		for k in _banner_wanted.keys():
			_banner_wanted[k] = false
	else:
		_banner_wanted[scope] = false
	if _active_scope == "" or (scope != "" and scope != _active_scope):
		return
	var old := _active_scope
	_active_scope = ""
	_destroy_slot(old)
	call_deferred("_load_slot", old)   # agli baar ke liye dobara preload


func _destroy_slot(scope: String) -> void:
	if not _slots.has(scope) or admob == null:
		_slots.erase(scope)
		return
	var slot: Dictionary = _slots[scope]
	_slots.erase(scope)
	var methods: Array = ["remove_banner_ad", "hide_banner_ad"] if slot["kind"] == "banner" \
			else ["destroy_native_ad", "remove_native_ad", "hide_native_ad"]
	for m in methods:
		if admob.has_method(m):
			admob.call(m, slot["id"])
			return


# GameScreen me use hota hai (sub keys)
func show_level_banner_if_enabled(container: Control = null) -> void:
	show_banner("level", container)

func hide_level_banner() -> void:
	hide_banner()


# ----------------------------------------------------------------------
# Interstitial (scope-wise: "common" / "sub")
# ----------------------------------------------------------------------
func is_interstitial_ready(scope: String = "common") -> bool:
	if not _inter_ads.has(scope):
		return false
	if Time.get_unix_time_from_system() - float(_inter_ads[scope]["t"]) > AD_MAX_AGE_SEC:
		_inter_ads.erase(scope)
		return false
	return true


func preload_interstitial(scope: String = "common") -> void:
	if _ads_blocked():
		return
	if admob == null or not _initialized or not INTER_CFG.has(scope):
		return
	if _inter_loading_scope.get(scope, false) or is_interstitial_ready(scope):
		return
	var cfg: Dictionary = INTER_CFG[scope]
	if not RemoteConfig.get_flag(cfg["flag"]):
		return   # flag false: preload bhi nahi
	var steps := _make_steps([
		["inter", cfg["preload"]],
		["inter", cfg["final"]],
	])
	if steps.is_empty():
		return
	_inter_loading_scope[scope] = true
	_run_chain(steps, func(ok: bool, _k: String, ad_id: String):
		_inter_loading_scope[scope] = false
		if ok:
			_inter_ads[scope] = {"id": ad_id, "t": Time.get_unix_time_from_system()}
			print("[AdManager] interstitial ready scope=", scope)
		else:
			push_warning("AdManager: interstitial '%s' preload + fallback dono fail" % scope)
	)


# Back press par call karo. on_done hamesha call hoga (ad dikha ya nahi).
func show_interstitial(scope: String, on_done: Callable) -> void:
	if _ads_blocked():
		on_done.call()
		return
	print("[AdManager] show_interstitial scope=", scope,
		" init=", _initialized,
		" flag=", RemoteConfig.get_flag(INTER_CFG[scope]["flag"]) if INTER_CFG.has(scope) else "?",
		" ready=", is_interstitial_ready(scope))
	if admob == null or not INTER_CFG.has(scope) \
			or not RemoteConfig.get_flag(INTER_CFG[scope]["flag"]) \
			or not is_interstitial_ready(scope):
		preload_interstitial(scope)
		on_done.call()
		return
	var ad_id: String = _inter_ads[scope]["id"]
	_inter_ads.erase(scope)
	_inter_done_cb = on_done
	_block_appopen_until_ms = Time.get_ticks_msec() + 120000
	admob.show_interstitial_ad(ad_id)
	preload_interstitial(scope)


# Purane naam (Leaderboard / Profile / Shop / Chapters me use ho rahe hain)
func show_interstitial_common(on_done: Callable) -> void:
	show_interstitial("common", on_done)


func show_interstitial_on_back(on_done: Callable) -> void:
	show_interstitial("sub", on_done)

func _on_inter_closed() -> void:
	_block_appopen_until_ms = Time.get_ticks_msec() + 2000
	if _inter_done_cb.is_valid():
		var cb := _inter_done_cb
		_inter_done_cb = Callable()
		cb.call()
	for s in INTER_CFG.keys():
		preload_interstitial(s)

# ----------------------------------------------------------------------
# App Open (main_appopen_id) - background se wapas aane par
# ----------------------------------------------------------------------
var _appopen := {}
var _appopen_loading := false
var _appopen_showing := false

func preload_appopen() -> void:
	if _ads_blocked():
		return
	if admob == null or not _initialized or _appopen_loading:
		return
	if not RemoteConfig.get_flag("main_show_appopen"):
		return
	if not _appopen.is_empty() and Time.get_unix_time_from_system() - float(_appopen["t"]) < APPOPEN_MAX_AGE_SEC:
		return
	var steps := _make_steps([["appopen", "main_appopen_id"]])
	if steps.is_empty():
		return
	_appopen_loading = true
	_run_chain(steps, func(ok: bool, _k: String, ad_id: String):
		_appopen_loading = false
		if ok:
			_appopen = {"id": ad_id, "t": Time.get_unix_time_from_system()}
			print("[AdManager] app open ready")
	)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if Time.get_ticks_msec() < _suppress_appopen_until_ms:
			return
		if _paused_at_ms == 0:
			_paused_at_ms = Time.get_ticks_msec()
		_went_background = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		if Time.get_ticks_msec() < _suppress_appopen_until_ms:
			# dialog band hua: is resume ko ignore karo, phir suppress hatao
			_paused_at_ms = 0
			_went_background = false
			_suppress_appopen_until_ms = Time.get_ticks_msec() + 1500
			return
		_try_show_appopen()

func _try_show_appopen() -> void:
	var paused_for := Time.get_ticks_msec() - _paused_at_ms
	var was_paused := _paused_at_ms != 0
	_paused_at_ms = 0
	var real_bg := _went_background
	_went_background = false

	if admob == null or not _initialized or not was_paused or not real_bg or _appopen_showing:
		return
	# Fresh install / cold start ke turant baad nahi
	if Time.get_ticks_msec() - _started_at_ms < APPOPEN_COLD_START_GRACE_MS:
		return
	if paused_for < APPOPEN_MIN_BG_MS:
		return
	if Time.get_ticks_msec() < _block_appopen_until_ms:
		return
	if not RemoteConfig.get_flag("main_show_appopen"):
		return
	if _appopen.is_empty() or Time.get_unix_time_from_system() - float(_appopen["t"]) > APPOPEN_MAX_AGE_SEC:
		_appopen = {}
		preload_appopen()
		return
	_appopen = {}
	_appopen_showing = true
	admob.show_app_open_ad()

func _on_appopen_closed() -> void:
	_appopen_showing = false
	_block_appopen_until_ms = Time.get_ticks_msec() + 2000
	preload_appopen()

# ----------------------------------------------------------------------
# Rewarded (preload + cache)
# ----------------------------------------------------------------------
var _ready_ads := {}              # unit_id -> {"id": ad_id, "t": unix_time}
var _load_queue: Array = []
var _loading_unit := ""
var _load_token := 0
var _waiting := {}                # unit_id -> Callable
var _pending_unit := ""
signal rewarded_ready(unit: String)

const WANT_RETRY_DELAY := 4.0
var _wanted := {}

# GameScreen ke saare rewarded ads preload karo (flag ON hone par hi).
func preload_game_screen_ads() -> void:
	for pair in [
		["sub_show_back_reward", "sub_back_reward_id"],
		["sub_show_magic_reward", "sub_magic_reward_id"],
		["sub_show_shuffle_reward", "sub_shuffle_reward_id"],
		["challenge_reward_flag", "challenge_reward_id"],
	]:
		if RemoteConfig.get_flag(pair[0]):
			preload_rewarded(RemoteConfig.get_id(pair[1]))

func want_rewarded(unit: String) -> void:
	if unit == "":
		return
	_wanted[unit] = true
	preload_rewarded(unit, true)

func is_rewarded_ready(unit: String) -> bool:
	if not _ready_ads.has(unit):
		return false
	if Time.get_unix_time_from_system() - float(_ready_ads[unit]["t"]) > AD_MAX_AGE_SEC:
		_ready_ads.erase(unit)
		return false
	return true

func preload_rewarded(unit: String, front: bool = false) -> void:
	if admob == null or unit == "":
		return
	if is_rewarded_ready(unit) or unit == _loading_unit:
		return
	if _load_queue.has(unit):
		if front:
			_load_queue.erase(unit)
			_load_queue.push_front(unit)
		_pump_queue()
		return
	if front:
		_load_queue.push_front(unit)
	else:
		_load_queue.append(unit)
	_pump_queue()

func _pump_queue() -> void:
	if _loading_unit != "" or _load_queue.is_empty() or not _initialized:
		return
	_loading_unit = _load_queue.pop_front()
	_load_token += 1
	var token := _load_token
	var request := LoadAdRequest.new()
	request.set_ad_unit_id(_loading_unit)
	admob.load_rewarded_ad(request)
	get_tree().create_timer(LOAD_TIMEOUT).timeout.connect(func():
		if token == _load_token and _loading_unit != "":
			_finish_load(false, "")
	)

func _finish_load(ok: bool, ad_id: String) -> void:
	var unit := _loading_unit
	_loading_unit = ""
	_load_token += 1
	if unit == "":
		return
	if ok:
		_ready_ads[unit] = {"id": ad_id, "t": Time.get_unix_time_from_system()}
		_wanted.erase(unit)
		rewarded_ready.emit(unit)
	elif _wanted.has(unit):
		get_tree().create_timer(WANT_RETRY_DELAY).timeout.connect(func():
			if _wanted.has(unit):
				preload_rewarded(unit, true)
		)
	if _waiting.has(unit):
		var cb: Callable = _waiting[unit]
		_waiting.erase(unit)
		if ok:
			_show_ready(unit, cb)
		else:
			cb.call(false)
	_pump_queue()

func _show_ready(unit: String, cb: Callable) -> void:
	var ad_id: String = _ready_ads[unit]["id"]
	_ready_ads.erase(unit)
	_pending_reward_callback = cb
	_pending_unit = unit
	_block_appopen_until_ms = Time.get_ticks_msec() + 120000
	admob.show_rewarded_ad(ad_id)
	preload_rewarded(unit)

# on_reward(true) = reward mila, on_reward(false) = ad nahi mila / adhura chhoda.
func show_rewarded(ad_unit_id: String, on_reward: Callable) -> void:
	if admob == null or ad_unit_id == "":
		on_reward.call(false)
		return
	if is_rewarded_ready(ad_unit_id):
		_show_ready(ad_unit_id, on_reward)
		return
	if _waiting.has(ad_unit_id):
		return
	_waiting[ad_unit_id] = on_reward
	preload_rewarded(ad_unit_id, true)
	get_tree().create_timer(LOAD_TIMEOUT + 1.0).timeout.connect(func():
		if _waiting.get(ad_unit_id, Callable()) == on_reward:
			_waiting.erase(ad_unit_id)
			on_reward.call(false)
	)

func _on_rewarded_loaded(ad_info, _response_info) -> void:
	if _loading_unit == "":
		return
	_finish_load(true, str(ad_info.get_ad_id()))


func _on_rewarded_failed(_ad_info, _error_data) -> void:
	if _loading_unit != "":
		_finish_load(false, "")

func _on_reward_earned(_ad_info, _reward_data) -> void:
	if _pending_reward_callback.is_valid():
		_pending_reward_callback.call(true)
	_pending_reward_callback = Callable()
	if _pending_unit != "":
		preload_rewarded(_pending_unit)

func _on_rewarded_dismissed(_ad_info) -> void:
	_block_appopen_until_ms = Time.get_ticks_msec() + 2000
	if _pending_reward_callback.is_valid():
		_pending_reward_callback.call(false)
	_pending_reward_callback = Callable()
	if _pending_unit != "":
		preload_rewarded(_pending_unit)
		_pending_unit = ""
