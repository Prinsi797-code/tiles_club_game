extends Node
# ============================================================================
# AdManager.gd  —  add as an Autoload named "AdManager"
#   Project -> Project Settings -> Autoload -> path=this file, name=AdManager
# ============================================================================
#
# Thin wrapper around the community "Admob" node from:
#   https://github.com/godot-sdk-integrations/godot-admob   (AssetLib: "Admob")
#
# Setup:
#   1. AssetLib -> "Admob" (godot-sdk-integrations) -> Android + iOS install.
#   2. Project Settings -> Plugins -> enable it.
#   3. Add an "Admob" node as a child of this autoload and fill App ID /
#      ad unit IDs in the Inspector (use test IDs while developing).
#   4. Setter / method names can differ between plugin versions:
#      https://godot-sdk-integrations.github.io/godot-admob
#
# USAGE:
#   AdManager.show_rewarded(RemoteConfig.get_id("back_reward_id"), func(earned):
#       if earned:
#           GameData.undo_count += 1
#   )
#   Level screen:  AdManager.show_level_banner_if_enabled()
#   Main screen:   AdManager.hide_level_banner()   (MainMenu._ready() already does)

@onready var admob: Admob = get_node_or_null("Admob") as Admob

var _initialized := false
var _pending_reward_callback: Callable = Callable()

# Banner state
var _banner_id: String = ""     # loaded banner ka ad_id ("" = koi banner nahi)
var _banner_loading := false    # load chal raha hai
var _banner_wanted := false     # abhi screen par banner chahiye? (main menu = false)


func _ready() -> void:
	if admob == null:
		push_warning("AdManager: no 'Admob' child node found. Add the Admob addon node under this autoload before ads will work.")
		return
	print("[AdManager] found Admob node, waiting for native plugin singleton...")
	admob.initialization_completed.connect(func(status):
		_initialized = true
		print("[AdManager] initialization_completed fired! status = ", status)
	)
	admob.rewarded_ad_loaded.connect(_on_rewarded_loaded)
	admob.rewarded_ad_failed_to_load.connect(_on_rewarded_failed)
	admob.rewarded_ad_user_earned_reward.connect(_on_reward_earned)
	admob.banner_ad_loaded.connect(_on_banner_loaded)
	admob.banner_ad_failed_to_load.connect(_on_banner_failed)
	_wait_for_plugin_then_initialize()


# On iOS the native "AdmobPlugin" singleton isn't always registered with the
# Engine yet by the time this node's _ready() runs (startup race in the
# community plugin). So we poll a few frames until it shows up, force the
# Admob node to re-check for it, then initialize.
func _wait_for_plugin_then_initialize() -> void:
	var attempts := 0
	while not Engine.has_singleton("AdmobPlugin") and attempts < 300:
		attempts += 1
		await get_tree().process_frame
	if not Engine.has_singleton("AdmobPlugin"):
		push_warning("AdManager: AdmobPlugin singleton never appeared after %d frames." % attempts)
		return
	admob._update_plugin()  # force the node to grab the now-available singleton
	print("[AdManager] plugin singleton found after %d frame(s), calling initialize()..." % attempts)
	admob.initialize()


# ----------------------------------------------------------------------
# Rewarded
# ----------------------------------------------------------------------
# on_reward: called with `true` if the user watched to completion and
# earned the reward, `false` if the ad failed/was skipped/closed early.
func show_rewarded(ad_unit_id: String, on_reward: Callable) -> void:
	if admob == null or not _initialized or ad_unit_id == "":
		# Fail open: no SDK wired yet / no unit configured -> don't block play.
		on_reward.call(false)
		return
	_pending_reward_callback = on_reward
	var request := LoadAdRequest.new()
	request.set_ad_unit_id(ad_unit_id)
	admob.load_rewarded_ad(request)


func _on_rewarded_loaded(ad_info, _response_info) -> void:
	admob.show_rewarded_ad(ad_info.get_ad_id())


func _on_rewarded_failed(_ad_info, _error_data) -> void:
	if _pending_reward_callback.is_valid():
		_pending_reward_callback.call(false)
	_pending_reward_callback = Callable()


func _on_reward_earned(_ad_info, _reward_data) -> void:
	if _pending_reward_callback.is_valid():
		_pending_reward_callback.call(true)
	_pending_reward_callback = Callable()


# ----------------------------------------------------------------------
# Level banner (small 320x50 strip at the bottom)
# ----------------------------------------------------------------------
func show_level_banner_if_enabled() -> void:
	var flag_on := RemoteConfig.get_flag("level_banner_flag")
	var ad_unit_id: String = RemoteConfig.get_id("level_banner_id")
	print("[AdManager] show_level_banner_if_enabled: flag=", flag_on, " ad_unit_id=", ad_unit_id, " admob_null=", admob == null, " initialized=", _initialized)
	if not flag_on:
		return
	if admob == null or ad_unit_id == "":
		return

	_banner_wanted = true

	if _banner_id != "":
		admob.show_banner_ad(_banner_id)
		return
	if _banner_loading:
		return

	if not _initialized:
		if not admob.initialization_completed.is_connected(_on_init_for_banner.bind(ad_unit_id)):
			admob.initialization_completed.connect(_on_init_for_banner.bind(ad_unit_id), CONNECT_ONE_SHOT)
		return
	_load_banner_ad(ad_unit_id)

func _on_init_for_banner(_status, ad_unit_id: String) -> void:
	if _banner_wanted:
		_load_banner_ad(ad_unit_id)

func _load_banner_ad(ad_unit_id: String) -> void:
	print("[AdManager] calling load_banner_ad with unit=", ad_unit_id)
	_banner_loading = true
	var request := LoadAdRequest.new()
	request.set_ad_unit_id(ad_unit_id)
	request.set_ad_size(LoadAdRequest.RequestedAdSize.BANNER)
	request.set_ad_position(LoadAdRequest.AdPosition.BOTTOM)
	request.set_anchor_to_safe_area(true)
	admob.load_banner_ad(request)


func _on_banner_loaded(ad_info, _response_info) -> void:
	_banner_loading = false
	_banner_id = str(ad_info.get_ad_id())
	print("[AdManager] banner_ad_loaded! ad_id=", _banner_id, " wanted=", _banner_wanted)
	if _banner_wanted:
		admob.show_banner_ad(_banner_id)
	else:
		_destroy_banner()

func _on_banner_failed(_ad_info, error_data) -> void:
	_banner_loading = false
	push_warning("AdManager: banner ad failed to load - %s" % str(error_data))

func hide_level_banner() -> void:
	_banner_wanted = false
	_destroy_banner()


func _destroy_banner() -> void:
	if admob == null or _banner_id == "":
		return
	if admob.has_method("remove_banner_ad"):
		admob.remove_banner_ad(_banner_id)
	elif admob.has_method("hide_banner_ad"):
		admob.hide_banner_ad(_banner_id)
	_banner_id = ""


# ----------------------------------------------------------------------
# Native ad (bigger "Native Advanced" format) - kept for reference/rollback,
# no longer called from GameScreen.gd.
# ----------------------------------------------------------------------
func show_level_native_if_enabled(container: Control = null) -> void:
	var flag_on := RemoteConfig.get_flag("level_native_flag")
	var ad_unit_id: String = RemoteConfig.get_id("level_native_id")
	print("[AdManager] show_level_native_if_enabled: flag=", flag_on, " ad_unit_id=", ad_unit_id, " admob_null=", admob == null, " initialized=", _initialized, " container=", container)
	if not flag_on:
		return
	if admob == null or ad_unit_id == "" or container == null:
		return
	if not _initialized:
		if not admob.initialization_completed.is_connected(_on_init_for_native.bind(ad_unit_id, container)):
			admob.initialization_completed.connect(_on_init_for_native.bind(ad_unit_id, container), CONNECT_ONE_SHOT)
		return
	_load_native_ad(ad_unit_id, container)


func _on_init_for_native(_status, ad_unit_id: String, container: Control) -> void:
	_load_native_ad(ad_unit_id, container)

func _load_native_ad(ad_unit_id: String, container: Control) -> void:
	print("[AdManager] calling load_native_ad with unit=", ad_unit_id)
	admob.native_ad_loaded.connect(func(ad_info, _r):
		print("[AdManager] native_ad_loaded! attaching to container, ad_id=", ad_info.get_ad_id())
		admob.attach_native_ad_to_control(ad_info.get_ad_id(), container)
		admob.show_native_ad(ad_info.get_ad_id())
	, CONNECT_ONE_SHOT)
	admob.native_ad_failed_to_load.connect(func(_ad_info, error_data):
		push_warning("AdManager: native ad failed to load - %s" % str(error_data))
	, CONNECT_ONE_SHOT)
	var request := LoadAdRequest.new()
	request.set_ad_unit_id(ad_unit_id)
	admob.load_native_ad(request)
