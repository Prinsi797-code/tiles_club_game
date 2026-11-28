extends Node

const PREFS_PATH := "user://notif_prompt.cfg"
const PERM := "android.permission.POST_NOTIFICATIONS"
const MORNING_HOUR := 9          # 9 AM local time
const CHANNEL_ID := "daily_challenge"
const NOTIF_ID := 1
const NOTIF_TITLE := "You are free right now? 🎁"
const NOTIF_BODY := "Your Daily Challenge is ready. Tap to play and win rewards!"
var _scheduler = null
var _channel_created := false


func _ready():
	get_tree().on_request_permissions_result.connect(_on_perm_result)

	if OS.get_name() == "Android":
		if PERM in OS.get_granted_permissions():
			_set_allowed(true)
			schedule_daily()
		elif is_allowed():
			schedule_daily()
	elif OS.get_name() == "iOS":
		if _ensure_scheduler() and _scheduler.has_method("has_post_notifications_permission"):
			if _scheduler.has_post_notifications_permission():
				_set_allowed(true)
				schedule_daily()
		elif is_allowed():
			schedule_daily()
	elif is_allowed():
		schedule_daily()   # reschedule on every app open (keeps time correct)

func is_allowed() -> bool:
	var cf = ConfigFile.new()
	return cf.load(PREFS_PATH) == OK and bool(cf.get_value("notif", "allowed", false))


func _set_allowed(v: bool) -> void:
	var cf = ConfigFile.new()
	cf.load(PREFS_PATH)
	cf.set_value("notif", "allowed", v)
	cf.save(PREFS_PATH)
	print("NOTIF: allowed saved = ", v)


func has_asked() -> bool:
	var cf = ConfigFile.new()
	return cf.load(PREFS_PATH) == OK and bool(cf.get_value("notif", "asked", false))


func _set_asked(v: bool) -> void:
	var cf = ConfigFile.new()
	cf.load(PREFS_PATH)
	cf.set_value("notif", "asked", v)
	cf.save(PREFS_PATH)
	print("NOTIF: asked saved = ", v)


func last_shown() -> String:
	var cf = ConfigFile.new()
	if cf.load(PREFS_PATH) == OK:
		return str(cf.get_value("notif", "last_shown", ""))
	return ""


func mark_shown_today() -> void:
	var cf = ConfigFile.new()
	cf.load(PREFS_PATH)
	cf.set_value("notif", "last_shown", Time.get_date_string_from_system())
	cf.save(PREFS_PATH)

func request_permission() -> void:
	_set_asked(true)     # popup will not show again
	print("NOTIF: request_permission on ", OS.get_name())
	# dialog ke PAUSE/RESUME ko background na maane
	AdManager.suppress_appopen(120.0)
	if OS.get_name() == "Android":
		OS.request_permission(PERM)
	elif OS.get_name() == "iOS":
		if _ensure_scheduler():
			_scheduler.request_post_notifications_permission()
		else:
			AdManager.release_appopen_suppress()

func _on_perm_result(permission: String, granted: bool) -> void:
	if permission != PERM:
		return
	AdManager.release_appopen_suppress()
	_set_allowed(granted)
	if granted:
		schedule_daily()

func _on_plugin_perm_granted(_a = null, _b = null) -> void:
	AdManager.release_appopen_suppress()
	_set_allowed(true)
	schedule_daily()

func _on_plugin_perm_denied(_a = null, _b = null) -> void:
	AdManager.release_appopen_suppress()
	_set_allowed(false)
	
func _seconds_until_morning() -> int:
	var dt = Time.get_datetime_dict_from_system()   # local time
	var secs_today = dt.hour * 3600 + dt.minute * 60 + dt.second
	var diff = MORNING_HOUR * 3600 - secs_today
	if diff <= 60:
		diff += 86400
	return diff


func schedule_daily() -> void:
	if not is_allowed():
		return
	var delay = _seconds_until_morning()
	print("NOTIF: daily scheduled in ", delay, " sec")
	_schedule_plugin(delay)

func _new_plugin_class(cls_name: String):
	for c in ProjectSettings.get_global_class_list():
		if c["class"] == cls_name:
			return load(c["path"]).new()
	if ClassDB.class_exists(cls_name):
		return ClassDB.instantiate(cls_name)
	return null

func _ensure_scheduler() -> bool:
	if _scheduler != null:
		return true
	_scheduler = _new_plugin_class("NotificationScheduler")
	if _scheduler == null:
		push_warning("DailyNotif: notification plugin is not installed/enabled")
		return false
	add_child(_scheduler)
	for s in _scheduler.get_signal_list():
		var sname: String = s["name"]
		if "permission" in sname:
			if "granted" in sname:
				_scheduler.connect(sname, _on_plugin_perm_granted)
			elif "denied" in sname:
				_scheduler.connect(sname, _on_plugin_perm_denied)
	_scheduler.initialize()
	return true


func _create_android_channel() -> void:
	if _channel_created or OS.get_name() != "Android":
		return
	var ch = _new_plugin_class("NotificationChannel")
	if ch != null:
		ch.set_id(CHANNEL_ID)
		ch.set_name("Daily Challenge")
		ch.set_description("Daily Challenge reminders")
		ch.set_importance(3)      # 3 = DEFAULT importance
		_scheduler.create_notification_channel(ch)
		_channel_created = true


func _schedule_plugin(delay_sec: int) -> void:
	if not _ensure_scheduler():
		return
	_create_android_channel()

	var data = _new_plugin_class("NotificationData")
	if data == null:
		return
	data.set_id(NOTIF_ID)
	data.set_title(NOTIF_TITLE)
	data.set_content(NOTIF_BODY)
	data.set_delay(delay_sec)
	data.set_interval(86400)      # repeat every 24 hours
	if OS.get_name() == "Android":
		data.set_channel_id(CHANNEL_ID)
		data.set_small_icon_name("ic_notification")   # Android only
	_scheduler.schedule(data)
