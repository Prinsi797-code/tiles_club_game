class_name SaleOffer
extends RefCounted

const PREFS_PATH := "user://sale_offer.cfg"
const MIN_DAYS_SINCE_INSTALL := 10
const MIN_LEVELS_COMPLETED := 20
const OFFER_HOURS := 24
const COOLDOWN_DAYS := 7

const TEST_MODE := false

static func _now() -> float:
	return Time.get_unix_time_from_system()

static func register_install() -> void:
	var cf = ConfigFile.new()
	cf.load(PREFS_PATH)
	if float(cf.get_value("sale", "first_open", 0.0)) <= 0.0:
		cf.set_value("sale", "first_open", _now())
		cf.save(PREFS_PATH)

static func _levels_completed() -> int:
	return int(GameData.max_level) - 1
	
static func is_active() -> bool:
	if TEST_MODE:
		var tcf = ConfigFile.new()
		tcf.load(PREFS_PATH)
		var tstart = float(tcf.get_value("sale", "offer_start", 0.0))
		if tstart <= 0.0 or _now() - tstart >= OFFER_HOURS * 3600.0:
			tcf.set_value("sale", "offer_start", _now())
			tcf.save(PREFS_PATH)
		return true

	if GameData.get("ads_removed") == true:
		return false

	var cf = ConfigFile.new()
	cf.load(PREFS_PATH)
	var now = _now()
	var first_open = float(cf.get_value("sale", "first_open", 0.0))
	if first_open <= 0.0:
		register_install()
		return false
	if now - first_open < MIN_DAYS_SINCE_INSTALL * 86400.0:
		return false
	if _levels_completed() < MIN_LEVELS_COMPLETED:
		return false

	var start = float(cf.get_value("sale", "offer_start", 0.0))
	var offer_len = OFFER_HOURS * 3600.0
	if start > 0.0:
		if now - start < offer_len:
			return true                                   # offer running
		if now - start < offer_len + COOLDOWN_DAYS * 86400.0:
			return false                                  # cooling down
	# start a new offer
	cf.set_value("sale", "offer_start", now)
	cf.save(PREFS_PATH)
	return true


static func remaining_seconds() -> int:
	var cf = ConfigFile.new()
	if cf.load(PREFS_PATH) != OK:
		return 0
	var start = float(cf.get_value("sale", "offer_start", 0.0))
	if start <= 0.0:
		return 0
	return maxi(0, int(start + OFFER_HOURS * 3600.0 - _now()))
