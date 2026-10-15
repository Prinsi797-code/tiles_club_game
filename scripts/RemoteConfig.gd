extends Node
# ============================================================================
# RemoteConfigManager.gd  —  add as an Autoload named "RemoteConfig"
#   Project -> Project Settings -> Autoload -> path=this file, name=RemoteConfig
# ============================================================================
#
# Fetches your Firebase Remote Config parameter values using the same two
# REST calls the official Firebase client SDKs make internally:
#   1) Firebase Installations -> register this device, get an auth token
#   2) Remote Config "fetch" endpoint -> get all parameter values
#
# WHY THIS WAY: this needs ZERO native plugin. Just Godot's built-in
# HTTPRequest. The endpoints below are the ones firebase-js-sdk itself
# calls (they are not the "official REST API" docs, which are only for
# editing the template from a trusted server — but this fetch flow is
# exactly what every client SDK does under the hood, so it's reliable in
# practice). If it ever fails (offline, endpoint change, etc.) the code
# always falls back to _defaults below, so ads/flags never break the game.
#
# SETUP — filled in from Firebase console -> Project settings / GoogleService-Info.plist:
const PROJECT_ID := "tile-club-game"
const WEB_API_KEY := "AIzaSyAmBC5X2FfjG8nZEcEejY8MH2OF7WF0rx0"
const APP_ID := "1:171168361042:ios:f90a3a26973f431b8e8d8b"

const CACHE_PATH := "user://remote_config_cache.json"
const FETCH_COOLDOWN_SEC := 3600.0  # don't hammer the endpoint - refetch hourly (testing me 0 kar do)

signal config_ready

# Local defaults — MUST mirror your Firebase console values. Used the very
# first time the app runs (before any fetch completes) and whenever a
# fetch fails (offline etc). Keep these in sync with the console manually.
var _defaults := {
	"back_reward_ad_flag": 1,      "back_reward_ad_id": "ca-app-pub-3940256099942544/1712485313",
	"magic_reward_flag": 1,     "magic_reward_id": "ca-app-pub-3940256099942544/1712485313",
	"shuffle_reward_flag": 1,   "shuffle_reward_id": "ca-app-pub-3940256099942544/1712485313",
	"level_native_flag": 1,     "level_native_id": "ca-app-pub-3940256099942544/3986624511",
	"level_banner_flag": 1,     "level_banner_id": "ca-app-pub-3940256099942544/6300978111",
	"challenge_reward_flag": 1, "challenge_reward_id": "ca-app-pub-3940256099942544/1712485313",

	# ---- Shop (group: shop_packages) ----
	"coin_1": 240, "coin_2": 720, "coin_3": 1500,
	"coin_4": 3200, "coin_5": 6600, "coin_6": 15000,
	"remove_Ads_coin": 300,

	"super_bundle_coin": 1200,      "super_bundle_back": 3,      "super_bundle_magic": 3,      "super_bundle_shuffle": 3,
	"mega_bundle_coin": 3000,       "mega_bundle_back": 6,       "mega_bundle_magic": 6,       "mega_bundle_shuffle": 6,
	"brilliance_bundle_coin": 6800, "brilliance_bundle_back": 12, "brilliance_bundle_magic": 12, "brilliance_bundle_shuffle": 12,
	"ultimate_bundle_coin": 15000,  "ultimate_bundle_back": 25,  "ultimate_bundle_magic": 25,  "ultimate_bundle_shuffle": 25,
}

var _values: Dictionary = {}
var _fid := ""
var _installation_token := ""
var _last_fetch_unix := 0


func _ready() -> void:
	_values = _defaults.duplicate()
	_load_cache()
	fetch()


# Bool flags: 1 = show ad, 0 = don't.
func get_flag(key: String) -> bool:
	return int(_values.get(key, _defaults.get(key, 0))) == 1


# String / ad-unit-id values.
func get_id(key: String) -> String:
	return String(_values.get(key, _defaults.get(key, "")))


# Number values (Firebase sab kuch string me bhejta hai, isliye int() zaroori hai).
func get_int(key: String) -> int:
	return int(_values.get(key, _defaults.get(key, 0)))


func fetch() -> void:
	if PROJECT_ID.begins_with("YOUR_") or WEB_API_KEY.begins_with("YOUR_"):
		push_warning("RemoteConfig: PROJECT_ID / WEB_API_KEY not set yet, using local defaults.")
		return
	if Time.get_unix_time_from_system() - _last_fetch_unix < FETCH_COOLDOWN_SEC:
		return
	if _fid == "" or _installation_token == "":
		_register_installation()
	else:
		_do_fetch()


# ---------------------------------------------------------------------------
# Step 1: register this device as a Firebase "installation" to get a token.
# ---------------------------------------------------------------------------
func _register_installation() -> void:
	_fid = _generate_fid()
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_installation_response.bind(http))
	var url := "https://firebaseinstallations.googleapis.com/v1/projects/%s/installations" % PROJECT_ID
	var headers := ["Content-Type: application/json", "x-goog-api-key: %s" % WEB_API_KEY]
	var body := JSON.stringify({
		"fid": _fid,
		"appId": APP_ID,
		"authVersion": "FIS_v2",
		"sdkVersion": "godot/1.0.0",
	})
	http.request(url, headers, HTTPClient.METHOD_POST, body)


func _on_installation_response(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, http: HTTPRequest) -> void:
	http.queue_free()
	if code != 200 and code != 201:
		push_warning("RemoteConfig: installation register failed (%d)" % code)
		return
	var json = JSON.parse_string(body.get_string_from_utf8())
	if json and json.has("authToken"):
		_installation_token = json["authToken"].get("token", "")
		_do_fetch()


# ---------------------------------------------------------------------------
# Step 2: fetch the actual parameter values.
# ---------------------------------------------------------------------------
func _do_fetch() -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_fetch_response.bind(http))
	var url := "https://firebaseremoteconfig.googleapis.com/v1/projects/%s/namespaces/firebase:fetch?key=%s" % [PROJECT_ID, WEB_API_KEY]
	var headers := ["Content-Type: application/json"]
	var body := JSON.stringify({
		"app_instance_id": _fid,
		"app_id": APP_ID,
		"app_instance_id_token": _installation_token,
		"language_code": "en-US",
		"sdk_version": "godot/1.0.0",
	})
	http.request(url, headers, HTTPClient.METHOD_POST, body)


func _on_fetch_response(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, http: HTTPRequest) -> void:
	http.queue_free()
	if code != 200:
		push_warning("RemoteConfig: fetch failed (%d) - keeping cached/default values" % code)
		return
	var json = JSON.parse_string(body.get_string_from_utf8())
	if json == null or not json.has("entries"):
		return
	var entries: Dictionary = json["entries"]
	for key in entries.keys():
		_values[key] = entries[key]
	_last_fetch_unix = Time.get_unix_time_from_system()
	_save_cache()
	config_ready.emit()


func _generate_fid() -> String:
	var chars := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"
	var s := "c"  # first char fixed like real FIDs, rest random - good enough here
	for i in range(21):
		s += chars[randi() % chars.length()]
	return s


func _save_cache() -> void:
	var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({
			"values": _values, "fid": _fid,
			"token": _installation_token, "t": _last_fetch_unix,
		}))


func _load_cache() -> void:
	if not FileAccess.file_exists(CACHE_PATH):
		return
	var f := FileAccess.open(CACHE_PATH, FileAccess.READ)
	var json = JSON.parse_string(f.get_as_text())
	if json:
		for k in json.get("values", {}).keys():
			_values[k] = json["values"][k]
		_fid = json.get("fid", "")
		_installation_token = json.get("token", "")
		_last_fetch_unix = json.get("t", 0)
