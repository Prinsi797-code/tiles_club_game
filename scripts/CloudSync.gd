extends Node
# ---------------------------------------------------------------
# CloudSync (autoload singleton)
# ---------------------------------------------------------------
# Login with Google / Apple + saving the player's progress in the database.
#
# The game still runs fully on the device. Only when the player is logged
# in does this script upload the local save (levels, coins, magic/shuffle/
# back counts, wisdom, daily challenges, profile, ...) to the backend and
# download it again on a new phone.
#
#   Flow:  login button -> provider returns a token -> POST /auth/google|apple
#          -> Sanctum access token saved -> first sync (server merges local
#          save with the cloud save) -> local save replaced by merged result.
#   After that every GameData.save_game() triggers a debounced sync.
#
# ---- Google sign-in (needs a plugin) ----
# Godot has no built-in Google login. Install a Google Sign-In plugin for
# Android/iOS, then wire it up once at startup (e.g. in MainMenu._ready or a
# small autoload):
#
#   CloudSync.google_sign_in_starter = func(): MyGooglePlugin.sign_in()
#   # when the plugin returns an ID token:
#   MyGooglePlugin.signed_in.connect(func(id_token): CloudSync.login_with_google_token(id_token))
#   MyGooglePlugin.failed.connect(func(msg): CloudSync.report_login_failure(msg))
#
# The ID token's audience must be the same client id as GOOGLE_CLIENT_ID
# in the Laravel .env (use the *Web* client id when requesting the token).
#
# ---- Sign in with Apple ----
# Works out of the box on iOS through the GodotApplePluginsAuthenticationServices
# addon that is already in this project.

signal login_finished(success: bool, message: String)
signal sync_finished(success: bool)

const SYNC_DELAY := 4.0   # seconds of quiet after the last save before uploading

# ---- Google sign-in (no extra plugin: system browser + OAuth PKCE) ----
# Google Cloud Console -> APIs & Services -> Credentials -> Create OAuth
# client ID -> type "iOS", bundle id com.hevin.tileclub. Paste its client id here:
const GOOGLE_IOS_CLIENT_ID := "171168361042-fsd7dmftcejnss4rp0ici0t6sqi70rsg.apps.googleusercontent.com"   # e.g. "1234567890-abcdefg.apps.googleusercontent.com"
const GOOGLE_AUTH_URL := "https://accounts.google.com/o/oauth2/v2/auth"
const GOOGLE_TOKEN_URL := "https://oauth2.googleapis.com/token"

# Set by the Google plugin glue code (see above). Must start the Google flow.
var google_sign_in_starter: Callable = Callable()

# GameData.apply_cloud_snapshot() sets this while it rewrites the local save,
# so those saves don't immediately trigger another upload.
var applying_snapshot := false

var _timer: Timer
var _syncing := false
var _resync := false
var _apple_controller = null   # kept alive while the Apple sheet is open
var _google_session = null      # kept alive while the Google browser sheet is open
var _google_verifier := ""
var _google_state := ""
var _last_error := ""          # last sync error, shown to the player if login-sync fails


func _ready():
	_setup_google_native()
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = SYNC_DELAY
	_timer.timeout.connect(func(): sync_now())
	add_child(_timer)
	# Pick up changes made on another device / push anything left over.
	if is_logged_in():
		call_deferred("sync_now")


func _notification(what):
	# Don't lose the last few seconds of progress when the app is backgrounded.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_logged_in() and not _timer.is_stopped():
			_timer.stop()
			sync_now()


# ---------------------------------------------------------------
# State helpers
# ---------------------------------------------------------------

func is_logged_in() -> bool:
	return GameData.account_provider != "" and GameData.auth_token != ""


func provider_label() -> String:
	match GameData.account_provider:
		"google": return "Google"
		"apple": return "Apple"
	return ""


func apple_available() -> bool:
	return OS.get_name() == "iOS" and ClassDB.class_exists("ASAuthorizationController")


func google_native_available() -> bool:
	return OS.get_name() == "iOS" and ClassDB.class_exists("ASWebAuthenticationSession") and GOOGLE_IOS_CLIENT_ID != ""


# Android: no plugin needed - login runs in the phone's browser through the
# backend (/auth/google/web/start) and the app polls until it is finished.
func google_web_available() -> bool:
	return OS.get_name() == "Android"


func google_available() -> bool:
	return google_sign_in_starter.is_valid() or google_native_available() or google_web_available() or _google_native_plugin != null


# "com.googleusercontent.apps.1234-abc" (the iOS client id, reversed)
func _google_scheme() -> String:
	return "com.googleusercontent.apps." + GOOGLE_IOS_CLIENT_ID.trim_suffix(".apps.googleusercontent.com")


# ---------------------------------------------------------------
# Login
# ---------------------------------------------------------------

func start_google_login():
	print("[Google] tapped, plugin=", google_sign_in_starter.is_valid(), " native=", google_native_available())
	if google_sign_in_starter.is_valid():
		google_sign_in_starter.call()
		return
	if _google_native_plugin != null:
		_google_native_plugin.signInWithGoogleButton()   # always shows the account picker
		return
	if google_web_available():
		_start_google_backend_login()
		return
	if GOOGLE_IOS_CLIENT_ID == "":
		_fail("Google sign-in: GOOGLE_IOS_CLIENT_ID is empty in CloudSync.gd.")
		return
	if not google_native_available():
		_fail("Google sign-in is not available on this device.")
		return
	_start_google_web_login()


# ---- Android: native Google popup (Credential Manager bottom sheet) ----
const GOOGLE_WEB_CLIENT_ID := "171168361042-rfrm37j059pj247dkesb0t7orcfolj59.apps.googleusercontent.com"
var _google_native_plugin: Object = null

func _setup_google_native():
	if OS.get_name() != "Android" or not Engine.has_singleton("GodotGoogleSignIn"):
		return
	_google_native_plugin = Engine.get_singleton("GodotGoogleSignIn")
	_google_native_plugin.connect("sign_in_success", _on_google_native_success)
	_google_native_plugin.connect("sign_in_failed", _on_google_native_failed)
	_google_native_plugin.initialize(GOOGLE_WEB_CLIENT_ID)
	print("[Google] native Android plugin ready")


func _on_google_native_success(id_token: String, _email: String, _display_name: String):
	call_deferred("login_with_google_token", id_token)


func _on_google_native_failed(error: String):
	print("[Google] native sign-in failed: ", error)
	call_deferred("_fail", "Google sign-in failed: %s" % error)


# ---- Android: sign in through the system browser + backend, then poll ----
const GOOGLE_POLL_INTERVAL := 2.0
const GOOGLE_POLL_TIMEOUT := 150.0   # seconds before we give up waiting

var _gweb_state := ""
var _gweb_timer: Timer = null
var _gweb_elapsed := 0.0
var _gweb_request_busy := false


func _start_google_backend_login():
	var crypto := Crypto.new()
	_gweb_state = _b64url(crypto.generate_random_bytes(24))   # 32 url-safe chars
	_gweb_elapsed = 0.0
	_gweb_request_busy = false

	var query := HTTPClient.new().query_string_from_dict({
		"state": _gweb_state,
		"platform": ApiClient.platform_name(),
	})
	var url: String = ApiClient.BASE_URL + "/auth/google/web/start?" + query
	print("[Google] opening browser for Android login")
	var err := OS.shell_open(url)
	if err != OK:
		_gweb_state = ""
		_fail("Could not open the browser for Google sign-in.")
		return

	if _gweb_timer == null:
		_gweb_timer = Timer.new()
		_gweb_timer.one_shot = false
		_gweb_timer.wait_time = GOOGLE_POLL_INTERVAL
		_gweb_timer.timeout.connect(_poll_google_backend)
		add_child(_gweb_timer)
	_gweb_timer.start()


func _stop_google_backend_poll():
	_gweb_state = ""
	_gweb_request_busy = false
	if _gweb_timer != null:
		_gweb_timer.stop()

func _poll_google_backend():
	if _gweb_state == "":
		_stop_google_backend_poll()
		return
	_gweb_elapsed += GOOGLE_POLL_INTERVAL
	if _gweb_elapsed > GOOGLE_POLL_TIMEOUT:
		_stop_google_backend_poll()
		_fail("Google sign-in timed out. Please try again.")
		return
	if _gweb_request_busy:
		return
	_gweb_request_busy = true
	var polled_state := _gweb_state
	ApiClient.google_web_poll(polled_state, func(success, data, err):
		_gweb_request_busy = false
		if _gweb_state == "" or _gweb_state != polled_state:
			return 
		if data.is_empty():
			return   # network hiccup - keep polling until the timeout
		var status := str(data.get("status", ""))
		if status == "pending":
			return
		_stop_google_backend_poll()
		if success and status == "done":
			_on_login_response(true, data, "", "google")
		else:
			_fail(err if err != "" else "Google sign-in failed. Please try again.")
	)

func _b64url(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").replace("=", "")

func _start_google_web_login():
	var crypto := Crypto.new()
	_google_verifier = _b64url(crypto.generate_random_bytes(48))
	_google_state = _b64url(crypto.generate_random_bytes(16))

	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(_google_verifier.to_utf8_buffer())
	var challenge := _b64url(ctx.finish())

	var params := {
		"client_id": GOOGLE_IOS_CLIENT_ID,
		"redirect_uri": _google_scheme() + ":/oauth2redirect",
		"response_type": "code",
		"scope": "openid email profile",
		"code_challenge": challenge,
		"code_challenge_method": "S256",
		"state": _google_state,
	}
	var url := GOOGLE_AUTH_URL + "?" + HTTPClient.new().query_string_from_dict(params)
	print("[Google] opening browser sheet, scheme=", _google_scheme())

	_google_session = ClassDB.instantiate("ASWebAuthenticationSession")
	_google_session.connect("completed", _on_google_web_completed)
	_google_session.connect("failed", func(msg):
		print("[Google] web auth failed: ", msg)
		_google_session = null
		_fail("Google sign-in failed: %s" % msg)
	)
	_google_session.connect("canceled", func():
		print("[Google] web auth canceled")
		_google_session = null
		_fail("Google sign-in was cancelled.")
	)
	var started = _google_session.call("start", url, _google_scheme(), false)
	if not started:
		_google_session = null
		_fail("Could not open the Google sign-in page.")


func _on_google_web_completed(callback_url: String):
	_google_session = null
	print("[Google] callback received (len=", callback_url.length(), ")")
	var query := callback_url.get_slice("?", 1) if callback_url.contains("?") else ""
	var q := {}
	for pair in query.split("&"):
		var kv = pair.split("=", true, 1)
		if kv.size() == 2:
			q[kv[0]] = kv[1].uri_decode()
	if q.has("error"):
		_fail("Google sign-in failed: %s" % q["error"])
		return
	if str(q.get("state", "")) != _google_state or not q.has("code"):
		_fail("Google sign-in returned an invalid response.")
		return
	_exchange_google_code(str(q["code"]))


func _exchange_google_code(code: String):
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	req.request_completed.connect(func(result, http_code, _h, body):
		req.queue_free()
		var text: String = body.get_string_from_utf8()
		print("[Google] token exchange result=", result, " http_code=", http_code)
		var parsed = JSON.parse_string(text)
		if result != HTTPRequest.RESULT_SUCCESS or typeof(parsed) != TYPE_DICTIONARY or str(parsed.get("id_token", "")) == "":
			print("[Google] token exchange body=", text)
			_fail("Google sign-in failed (token exchange).")
			return
		login_with_google_token(str(parsed["id_token"]))
	)
	var form := HTTPClient.new().query_string_from_dict({
		"client_id": GOOGLE_IOS_CLIENT_ID,
		"code": code,
		"code_verifier": _google_verifier,
		"grant_type": "authorization_code",
		"redirect_uri": _google_scheme() + ":/oauth2redirect",
	})
	var err := req.request(GOOGLE_TOKEN_URL, ["Content-Type: application/x-www-form-urlencoded"], HTTPClient.METHOD_POST, form)
	if err != OK:
		req.queue_free()
		_fail("Google sign-in failed to start (%d)." % err)

func login_with_google_token(id_token: String):
	print("[Google] token received, len=", id_token.length())
	if id_token == "":
		_fail("Google did not return a token.")
		return
	ApiClient.login_google(id_token, func(success, data, err):
		_on_login_response(success, data, err, "google")
	)

func start_apple_login():
	print("[Apple] tapped, available=", apple_available())
	if not apple_available():
		_fail("Sign in with Apple is only available on iPhone / iPad.")
		return
	_apple_controller = ClassDB.instantiate("ASAuthorizationController")
	_apple_controller.connect("authorization_completed", _on_apple_completed)
	_apple_controller.connect("authorization_failed", _on_apple_failed)
	_apple_controller.call("signin_with_scopes", ["email", "full_name"])


func _on_apple_completed(credential):
	if credential == null:
		_fail("Apple sign-in returned nothing.")
		return
	var token_bytes = credential.get("identity_token")
	var token := ""
	if typeof(token_bytes) == TYPE_PACKED_BYTE_ARRAY:
		token = (token_bytes as PackedByteArray).get_string_from_utf8()
	if token == "":
		_fail("Apple did not return an identity token.")
		return

	var full_name := ""
	var name_dict = credential.get("full_name")
	if typeof(name_dict) == TYPE_DICTIONARY:
		var parts: PackedStringArray = []
		for v in name_dict.values():
			if typeof(v) == TYPE_STRING and str(v).strip_edges() != "":
				parts.append(str(v).strip_edges())
		full_name = " ".join(parts)
	var email := str(credential.get("email"))
	if email == "<null>":
		email = ""

	ApiClient.login_apple(token, full_name, email, func(success, data, err):
		_apple_controller = null
		_on_login_response(success, data, err, "apple")
	)

func _on_apple_failed(error: String):
	print("[Apple] failed: ", error)
	_apple_controller = null
	_fail(error if error != "" else "Apple sign-in was cancelled.")


func report_login_failure(message: String):
	_fail(message)


func _fail(message: String):
	login_finished.emit(false, message)


func _on_login_response(success: bool, data: Dictionary, err: String, provider: String):
	print("[Login:", provider, "] success=", success, " err=", err)
	if not success:
		_fail(err if err != "" else "Login failed. Please try again.")
		return

	var token := str(data.get("access_token", ""))
	var user = data.get("user", {})
	if token == "" or typeof(user) != TYPE_DICTIONARY:
		_fail("Unexpected server response.")
		return

	GameData.auth_token = token
	GameData.user_id = int(user.get("id", -1))
	GameData.account_provider = provider
	var email = user.get("email", "")
	GameData.account_email = str(email) if typeof(email) == TYPE_STRING else ""
	GameData.cloud_revision = -1

	var snap = data.get("snapshot", null)
	if typeof(snap) == TYPE_DICTIONARY and not snap.is_empty():
		print("[Login] existing cloud save found, restoring: ", snap.get("progress", {}))
		GameData.apply_cloud_snapshot(snap)
		_timer.stop()   # nothing to upload right after a restore
		login_finished.emit(true, "")
		return

	GameData.save_game()
	print("[Login] new account, uploading local progress")
	sync_now(true, func(ok):
		login_finished.emit(true, "" if ok else "Logged in, but saving your progress failed: %s" % _last_error)
	)

func queue_sync():
	if applying_snapshot or not is_logged_in():
		return
	_timer.start(SYNC_DELAY)

func sync_now(first_link := false, done: Callable = Callable()):
	if not is_logged_in():
		if done.is_valid():
			done.call(false)
		return
	if _syncing:
		_resync = true
		if done.is_valid():
			done.call(false)
		return

	_syncing = true
	_resync = false
	var body := GameData.build_cloud_payload()

	print("[Sync] sending max_level=", body["progress"]["max_level"], " level=", body["progress"]["level"], "")
	ApiClient.sync_progress(body, func(success, data, err):
		_syncing = false
		_last_error = err
		print("[Sync] success=", success, " err=", err)
		if success:
			print("[Sync] server returned progress=", data.get("progress", {}))
			GameData.apply_cloud_snapshot(data)
		elif err.contains("Unauthenticated") or err.contains("401"):
			# Token was revoked / account deleted on the server.
			GameData.clear_account()
		sync_finished.emit(success)
		if done.is_valid():
			done.call(success)
		if _resync and is_logged_in():
			_timer.start(1.0)
	)


# ---------------------------------------------------------------
# Logout / delete
# ---------------------------------------------------------------

# The player keeps all progress on this device; it just stops syncing.
func logout():
	if is_logged_in():
		ApiClient.logout_account()   # best effort, result ignored
	_timer.stop()
	GameData.clear_account()


# Deletes the account AND all cloud data. done(success: bool, message: String)
func delete_account(done: Callable = Callable()):
	if not is_logged_in():
		if done.is_valid():
			done.call(false, "Not logged in")
		return
	ApiClient.delete_account(func(success, _data, err):
		if success:
			_timer.stop()
			GameData.clear_account()
		if done.is_valid():
			done.call(success, err)
	)
