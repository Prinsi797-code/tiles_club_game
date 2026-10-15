extends Node
# ---------------------------------------------------------------
# ApiClient (autoload singleton)
# ---------------------------------------------------------------

const BASE_URL := "https://tileclubgame.adinsignia.com/api"
const TOKEN_KEYS := ["token", "auth_token", "access_token", "bearer_token"]

const API_ENABLED := false
const LEADERBOARD_API_ENABLED := true

const CLOUD_API_ENABLED := true
const LOGIN_APPLE_PATH := "/auth/apple"
const LOGIN_GOOGLE_PATH := "/auth/google"
const LOGIN_GOOGLE_WEB_POLL_PATH := "/auth/google/web/poll"   # Android browser login (polling)
const LOGOUT_PATH := "/auth/logout"
const DELETE_ACCOUNT_PATH := "/account"
const PROGRESS_SYNC_PATH := "/progress/sync"
const PROGRESS_GET_PATH := "/progress"

const LEADERBOARD_CACHE_PATH := "user://leaderboard_cache.json"


# The single choke point every request goes through.
func _is_cloud_url(url: String) -> bool:
	var path = url.split("?")[0]
	for p in [LOGIN_APPLE_PATH, LOGIN_GOOGLE_PATH, LOGIN_GOOGLE_WEB_POLL_PATH, LOGOUT_PATH, DELETE_ACCOUNT_PATH, PROGRESS_SYNC_PATH, PROGRESS_GET_PATH]:
		if path.ends_with(p):
			return true
	return false


func _is_allowed(url: String) -> bool:
	if CLOUD_API_ENABLED and _is_cloud_url(url):
		return true
	if url.contains("/leaderboard"):
		return LEADERBOARD_API_ENABLED or API_ENABLED
	return API_ENABLED


func _deny(callback: Callable):
	if callback.is_valid():
		callback.call_deferred(false, {}, "api_disabled")


func init_user(callback: Callable = Callable()):
	var fields := {
		"device_id": GameData.device_id,
	}
	if platform_name() != "":
		fields["device_name"] = platform_name()
	if GameData.nickname != "":
		fields["nickname"] = GameData.nickname
	if GameData.portrait != "":
		fields["portrait"] = GameData.portrait_upload_name(GameData.portrait)

	_request_multipart(BASE_URL + "/user/init", fields, HTTPClient.METHOD_POST, false, func(success, data, err):
		if success:
			_apply_user_payload(data)
		if callback.is_valid():
			callback.call(success, data, err)
	)

func get_me(callback: Callable = Callable()):
	_request_json(BASE_URL + "/user/me", HTTPClient.METHOD_GET, true, func(success, data, err):
		if success:
			_apply_user_payload(data)
		if callback.is_valid():
			callback.call(success, data, err)
	)

func update_me(fields: Dictionary, callback: Callable = Callable()):
	_request_multipart(BASE_URL + "/user/me/update", fields, HTTPClient.METHOD_POST, true, func(success, data, err):
		if success:
			_apply_user_payload(data)
		if callback.is_valid():
			callback.call(success, data, err)
	)

func submit_score(level: int, points: int, callback: Callable = Callable()):
	_request_multipart(BASE_URL + "/score/submit", {"level": level, "points": points}, HTTPClient.METHOD_POST, true, func(success, data, err):
		if success:
			_apply_user_payload(data)
		if callback.is_valid():
			callback.call(success, data, err)
	)

func get_levels(callback: Callable = Callable()):
	_request_json(BASE_URL + "/levels", HTTPClient.METHOD_GET, false, callback)

func get_backgrounds(callback: Callable = Callable()):
	_request_json(BASE_URL + "/backgrounds", HTTPClient.METHOD_GET, false, callback)

func get_tiles(callback: Callable = Callable()):
	_request_json(BASE_URL + "/tiles", HTTPClient.METHOD_GET, false, callback)

func get_portraits(callback: Callable = Callable()):
	_request_json(BASE_URL + "/portrait", HTTPClient.METHOD_GET, false, callback)

func get_daily_challenge_calendar(month: String, callback: Callable = Callable()):
	var url = BASE_URL + "/daily-challenge/calendar?month=%s" % month.uri_encode()
	_request_json(url, HTTPClient.METHOD_GET, true, callback)

func complete_daily_challenge(date: String, callback: Callable = Callable()):
	_request_multipart(BASE_URL + "/daily-challenge/complete", {"date": date}, HTTPClient.METHOD_POST, true, func(success, data, err):
		if success:
			_apply_user_payload(data)
		if callback.is_valid():
			callback.call(success, data, err)
	)

func get_awards(year: int, callback: Callable = Callable()):
	_request_json(BASE_URL + "/user/awards?year=%d" % year, HTTPClient.METHOD_GET, true, callback)

func get_user_awards(user_id: int, year: int, callback: Callable = Callable()):
	_request_json(BASE_URL + "/user/%d/awards?year=%d" % [user_id, year], HTTPClient.METHOD_GET, false, callback)

func unlock_crown(crown_id: String, callback: Callable = Callable()):
	if crown_id == "":
		return
	_request_multipart(BASE_URL + "/user/crowns", {"crown": crown_id}, HTTPClient.METHOD_POST, true, callback)

func get_leaderboard(type: String, scope: String, country: String, callback: Callable = Callable()):
	if not (LEADERBOARD_API_ENABLED or API_ENABLED):
		if callback.is_valid():
			callback.call_deferred(true, GameData.build_local_leaderboard(type, scope), "")
		return

	var key = _leaderboard_key(type, scope, country)
	var cached = _leaderboard_cache_get(key)
	if not cached.is_empty():
		cached["_from_cache"] = true
		if callback.is_valid():
			callback.call_deferred(true, cached, "")

	var url = BASE_URL + "/leaderboard?type=%s&scope=%s" % [type.uri_encode(), scope.uri_encode()]
	if scope == "region" and country != "":
		url += "&country=%s" % country.uri_encode()
	
	if GameData.user_id > 0 and CloudSync.is_logged_in():
		url += "&user_id=%d" % GameData.user_id

	_request_json(url, HTTPClient.METHOD_GET, false, func(success, data, err):
		if success:
			_leaderboard_cache_put(key, data)
			if callback.is_valid():
				callback.call(true, data, "")
		elif cached.is_empty():
			if callback.is_valid():
				callback.call(false, data, err)
	)

func _leaderboard_key(type: String, scope: String, country: String) -> String:
	return "%s|%s|%s" % [type, scope, country if scope == "region" else ""]


func _leaderboard_cache_read() -> Dictionary:
	if not FileAccess.file_exists(LEADERBOARD_CACHE_PATH):
		return {}
	var f = FileAccess.open(LEADERBOARD_CACHE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _leaderboard_cache_get(key: String) -> Dictionary:
	var entry = _leaderboard_cache_read().get(key, {})
	if typeof(entry) == TYPE_DICTIONARY and typeof(entry.get("data", null)) == TYPE_DICTIONARY:
		return entry["data"]
	return {}


func _leaderboard_cache_put(key: String, data: Dictionary):
	var all = _leaderboard_cache_read()
	all[key] = {"saved_at": Time.get_unix_time_from_system(), "data": data}
	var f = FileAccess.open(LEADERBOARD_CACHE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(all))
	f.close()

func login_google(id_token: String, callback: Callable = Callable()):
	var body := {"id_token": id_token}
	if GameData.device_id != "":
		body["device_id"] = GameData.device_id
	if platform_name() != "":
		body["device_name"] = platform_name()
	_request_with_body(BASE_URL + LOGIN_GOOGLE_PATH, HTTPClient.METHOD_POST, body, false, callback)

func platform_name() -> String:
	match OS.get_name():
		"Android": return "android"
		"iOS": return "ios"
	return ""

func google_web_poll(state: String, callback: Callable = Callable()):
	_request_with_body(BASE_URL + LOGIN_GOOGLE_WEB_POLL_PATH, HTTPClient.METHOD_POST, {"state": state}, false, callback)

func login_apple(identity_token: String, full_name: String, email: String, callback: Callable = Callable()):
	var body := {"identity_token": identity_token}
	if GameData.device_id != "":
		body["device_id"] = GameData.device_id
	if platform_name() != "":
		body["device_name"] = platform_name()
	if full_name != "":
		body["name"] = full_name
	if email != "":
		body["email"] = email
	_request_with_body(BASE_URL + LOGIN_APPLE_PATH, HTTPClient.METHOD_POST, body, false, callback)

func logout_account(callback: Callable = Callable()):
	_request_with_body(BASE_URL + LOGOUT_PATH, HTTPClient.METHOD_POST, {}, true, callback)

func delete_account(callback: Callable = Callable()):
	_request_with_body(BASE_URL + DELETE_ACCOUNT_PATH, HTTPClient.METHOD_DELETE, {}, true, callback)

func sync_progress(body: Dictionary, callback: Callable = Callable()):
	_request_with_body(BASE_URL + PROGRESS_SYNC_PATH, HTTPClient.METHOD_POST, body, true, callback)

func get_progress(callback: Callable = Callable()):
	_request_with_body(BASE_URL + PROGRESS_GET_PATH, HTTPClient.METHOD_GET, {}, true, callback)

func _request_with_body(url: String, method: HTTPClient.Method, body: Dictionary, need_auth: bool, callback: Callable):
	if not _is_allowed(url):
		_deny(callback)
		return
	var headers = _auth_headers(need_auth)
	headers.append("Accept: application/json")
	var payload := ""
	if not body.is_empty():
		payload = JSON.stringify(body)
		headers.append("Content-Type: application/json")

	print("[API] -> ", method_name(method), " ", url)
	print("[API] headers=", _mask_headers(headers))
	print("[API] body=", _mask(payload))

	var req = HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	req.request_completed.connect(func(result, code, _headers, resp_body):
		_on_request_completed(req, result, code, resp_body, callback)
	)
	var err = req.request(url, headers, method, payload)
	if err != OK:
		req.queue_free()
		if callback.is_valid():
			callback.call(false, {}, "request() failed to start: %d" % err)


# ---------------------------------------------------------------
# Response -> GameData
# ---------------------------------------------------------------

func _apply_user_payload(data: Dictionary):
	var token = _extract_token(data)
	if token != "":
		GameData.auth_token = token

	var user = data.get("user", {})
	if typeof(user) != TYPE_DICTIONARY:
		GameData.save_game()
		return

	if user.has("id"):
		GameData.user_id = int(user["id"])
	if user.has("nickname"):
		GameData.nickname = str(user["nickname"])
	if user.has("portrait"):
		GameData.portrait = GameData.portrait_display_url(str(user["portrait"]))
	if user.has("country_code"):
		GameData.country_code = str(user["country_code"])
	if user.has("country_name"):
		GameData.country_name = str(user["country_name"])
	if user.has("is_online"):
		GameData.is_online = bool(user["is_online"])
	if user.has("wisdom_points"):
		GameData.server_wisdom_points = int(user["wisdom_points"])
	if user.has("levels_completed"):
		GameData.server_levels_completed = int(user["levels_completed"])
	if user.has("games_played"):
		GameData.server_games_played = int(user["games_played"])
	if user.has("daily_challenges_completed"):
		GameData.server_daily_challenges_completed = int(user["daily_challenges_completed"])
	if user.has("created_at"):
		GameData.server_created_at = str(user["created_at"])

	GameData.save_game()


func _extract_token(data: Dictionary) -> String:
	for key in TOKEN_KEYS:
		if data.has(key) and str(data[key]) != "":
			return str(data[key])
	var user = data.get("user", {})
	if typeof(user) == TYPE_DICTIONARY:
		for key in TOKEN_KEYS:
			if user.has(key) and str(user[key]) != "":
				return str(user[key])
	return ""


# ---------------------------------------------------------------
# Low-level HTTP helpers
# ---------------------------------------------------------------

func _auth_headers(need_auth: bool) -> PackedStringArray:
	var headers := PackedStringArray()
	if need_auth and GameData.auth_token != "":
		headers.append("Authorization: Bearer " + GameData.auth_token)
	return headers

func _request_json(url: String, method: HTTPClient.Method, need_auth: bool, callback: Callable):
	if not _is_allowed(url):
		_deny(callback)
		return
	print("[API] -> ", method_name(method), " ", url)
	var headers = _auth_headers(need_auth)
	headers.append("Accept: application/json")
	var req = HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	req.request_completed.connect(func(result, code, _headers, body):
		_on_request_completed(req, result, code, body, callback)
	)
	var err = req.request(url, headers, method)
	if err != OK:
		req.queue_free()
		if callback.is_valid():
			callback.call(false, {}, "request() failed to start: %d" % err)


func _request_multipart(url: String, fields: Dictionary, method: HTTPClient.Method, need_auth: bool, callback: Callable):
	if not _is_allowed(url):
		_deny(callback)
		return
	print("[ApiClient] -> ", url, " fields=", fields, " has_token=", GameData.auth_token != "")
	var boundary = "----TileClubBoundary%d" % Time.get_ticks_usec()
	var body := PackedByteArray()
	for key in fields.keys():
		var value = str(fields[key])
		var part = "--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [boundary, str(key), value]
		body.append_array(part.to_utf8_buffer())
	body.append_array(("--%s--\r\n" % boundary).to_utf8_buffer())

	var headers = _auth_headers(need_auth)
	headers.append("Accept: application/json")
	headers.append("Content-Type: multipart/form-data; boundary=" + boundary)

	var req = HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	req.request_completed.connect(func(result, code, _resp_headers, resp_body):
		_on_request_completed(req, result, code, resp_body, callback)
	)
	var err = req.request_raw(url, headers, method, body)
	if err != OK:
		req.queue_free()
		if callback.is_valid():
			callback.call(false, {}, "request_raw() failed to start: %d" % err)


func _on_request_completed(req: HTTPRequest, result: int, code: int, body: PackedByteArray, callback: Callable):
	req.queue_free()
	print("[API] <- result=", result, " http_code=", code)
	print("[API] <- raw body=", body.get_string_from_utf8())
	if not callback.is_valid():
		return

	if result != HTTPRequest.RESULT_SUCCESS:
		callback.call(false, {}, "network error (result=%d)" % result)
		return

	var text = body.get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		callback.call(false, {}, "bad response (HTTP %d): %s" % [code, text.left(160)])
		return

	if code < 200 or code >= 300 or parsed.get("success", true) == false:
		var msg = str(parsed.get("message", parsed.get("error", "HTTP %d" % code)))
		callback.call(false, parsed, msg)
		return

	callback.call(true, parsed, "")

func method_name(m: int) -> String:
	match m:
		HTTPClient.METHOD_GET: return "GET"
		HTTPClient.METHOD_POST: return "POST"
		HTTPClient.METHOD_DELETE: return "DELETE"
	return str(m)

func _short(t: String) -> String:
	if t.length() <= 24:
		return t
	return "%s...%s (len=%d)" % [t.left(12), t.right(8), t.length()]

func _mask(s: String) -> String:
	var d = JSON.parse_string(s)
	if typeof(d) != TYPE_DICTIONARY:
		return s
	for k in ["id_token", "identity_token"]:
		if d.has(k):
			d[k] = _short(str(d[k]))
	return JSON.stringify(d)


func _mask_headers(h: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for line in h:
		if line.begins_with("Authorization: Bearer "):
			out.append("Authorization: Bearer " + _short(line.substr(22)))
		else:
			out.append(line)
	return out
