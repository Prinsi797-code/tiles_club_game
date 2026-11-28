extends Node
# Global game state that survives scene changes (autoload singleton).
# Progress (level/coins/wisdom/etc.) is saved per-device in user:// storage,
# keyed by the device's unique id, so a fresh install always starts at
# Level 1 and returning to the same device resumes where it left off.
#
# LOCAL-FIRST MODE: the game currently makes NO API calls at all (see the
# switches at the top of ApiClient.gd). Everything the player earns -
# coins, wisdom, level progress, daily challenges, monthly awards, crowns,
# nickname/portrait - lives in this file's save data on the device. When a
# backend/DB is added later, build_backup_payload() (bottom of the
# "Google login" section) is the one place that gathers all of it.

# A brand-new player starts with nothing: coins and wisdom are earned by
# playing (wisdom +5 and coins +2 per match, plus bonuses on level clear).
var coins: int = 0
var wisdom: int = 0
var level: int = 1
# The furthest level the player has actually unlocked/reached. `level`
# is whatever level is currently loaded in GameScreen (which can be an
# older, already-cleared level replayed from the world map), while
# `max_level` never moves backwards and is what drives every "is this
# world/chapter/level unlocked?" check plus the Main Menu continue
# button.
var max_level: int = 1
# Set right before opening ChapterLevelsScreen so it knows which
# world/chapter's levels to list.
var selected_world_idx: int = 0
var selected_chapter_idx: int = 0
var hint_count: int = 5     # "magic" powerup - 5 free on a fresh install
var shuffle_count: int = 3  # 3 free on a fresh install
var undo_count: int = 5     # "back" powerup - 5 free on a fresh install
var blast_mode: bool = false
# Shop se back karne par kahan jana hai ("" = MainMenu). Sirf runtime, save nahi hota.
var shop_return_scene: String = ""
var shop_return_daily_date: String = ""   # agar Daily Challenge se shop gaye the
# ---- Random gift popup (hint / shuffle / back) ----
# Every 2-3 cleared levels (and, separately, every 2-3 cleared daily
# challenges) a "YOU GOT A GIFT!" popup shows with COLLECT. The counters
# below are saved so closing the app doesn't reset the streak.
const LEVEL_CLEAR_COINS := 2          # coins paid ONCE when a level is cleared
const REWARD_EVERY_MIN := 20
const REWARD_EVERY_MAX := 20
const REWARD_AMOUNT_MIN := 1
const REWARD_AMOUNT_MAX := 2
const REWARD_ON_REPLAY := false       # false = replaying an old level pays nothing
var reward_counts: Dictionary = {"level": 0, "daily": 0}
var reward_targets: Dictionary = {"level": 0, "daily": 0}
# Runtime only (NOT saved): hand-off to LevelCompleteScreen.
var pending_level_coins: int = 0
var pending_reward_popup: bool = false
var ads_removed: bool = false   # set true once remove_ads_pack is purchased/restored

# ---------------------------------------------------------------
# Daily Challenge (stored locally - see the "Daily challenges" section)
# ---------------------------------------------------------------
# Set by DailyChallengeCalendarScreen right before opening GameScreen
# for a daily-challenge run (instead of a normal numbered level).
# GameScreen checks `is_daily_challenge` to swap in a fixed board
# layout + the "Challenge Completed! +5 Wisdom" result screen, and to
# call complete_daily_challenge_local(daily_challenge_date) when the
# board is cleared. Transient - never persisted to the save file,
# always set fresh right before use. (The COMPLETED dates themselves
# are persisted: see `daily_completed` below.)
var is_daily_challenge: bool = false
var daily_challenge_date: String = ""   # "YYYY-MM-DD" of the day being played
var daily_challenge_wisdom_per: int = 5

var music_on: bool = true
var sfx_on: bool = true
var vibration_on: bool = true

# ---------------------------------------------------------------
# Theme: Background (built from the bgN images bundled in the app)
# ---------------------------------------------------------------
# [{id, name, image}, ...] - `image` is a res:// path. Filled once at
# launch by _build_local_backgrounds() (no API), and used to drive the
# Theme popup (Background tab). (Name kept from when this came from
# GET /api/backgrounds so nothing else has to change.)
var api_backgrounds: Array = []
var selected_background_id: int = -1

func _build_local_backgrounds():
	var list := []
	for i in range(1, _get_background_count() + 1):
		for ext in BG_IMAGE_EXTENSIONS:
			var path = "res://images/backgrounds/bg%d.%s" % [i, ext]
			if ResourceLoader.exists(path):
				list.append({"id": i, "name": "Background %d" % i, "image": path})
				break
	api_backgrounds = list

func apply_backgrounds_payload(data: Dictionary):
	var items = data.get("data", [])
	if typeof(items) != TYPE_ARRAY or items.is_empty():
		return
	api_backgrounds = items


# The background id actually in effect right now: whatever the player
# picked, or the first one from the API if they haven't picked yet.
func get_effective_background_id() -> int:
	if selected_background_id > 0:
		for bg in api_backgrounds:
			if int(bg.get("id", -1)) == selected_background_id:
				return selected_background_id
	if api_backgrounds.size() > 0:
		return int(api_backgrounds[0].get("id", -1))
	return -1


# Image URL for the background currently in effect, or "" if the API
# hasn't answered yet (screens just keep showing their flat fallback
# colour until this becomes available).
func get_selected_background_url() -> String:
	var id = get_effective_background_id()
	for bg in api_backgrounds:
		if int(bg.get("id", -1)) == id:
			return str(bg.get("image", ""))
	return ""


func select_background(id: int):
	selected_background_id = id
	save_game()


# ---------------------------------------------------------------
# Wisdom (stored locally)
# ---------------------------------------------------------------
# Wisdom is earned tile-by-tile and kept in `wisdom` (persisted in the
# save file). Every screen shows get_display_wisdom(). Nothing is sent
# anywhere while ApiClient.API_ENABLED is false. If the backend is ever
# switched back on, the old flow returns automatically: the value is
# mirrored to the DB (POST /api/user/me/update with the absolute
# wisdom_points, debounced by WISDOM_FLUSH_DELAY) and the server's
# answer is shown instead.
const WISDOM_FLUSH_DELAY := 2.0
var _wisdom_flush_queued: bool = false

# Wisdom earned per calendar month ("YYYY-MM" -> int). Feeds the local
# "THIS MONTH" leaderboard tab.
var monthly_wisdom: Dictionary = {}


# THE number to render anywhere wisdom is shown in the app.
func get_display_wisdom() -> int:
	if ApiClient.API_ENABLED and user_id >= 0:
		return server_wisdom_points
	return wisdom


func current_month_key() -> String:
	var now = Time.get_date_dict_from_system()
	return month_key(int(now["year"]), int(now["month"]))


func award_wisdom(amount: int):
	if amount == 0:
		return
	wisdom += amount
	var mk = current_month_key()
	monthly_wisdom[mk] = int(monthly_wisdom.get(mk, 0)) + amount
	if ApiClient.API_ENABLED:
		server_wisdom_points += amount   # optimistic, corrected by the server's reply
	save_game()
	_queue_wisdom_flush()


func _queue_wisdom_flush():
	if not ApiClient.API_ENABLED or _wisdom_flush_queued or user_id < 0:
		return
	_wisdom_flush_queued = true
	var tree = Engine.get_main_loop()
	if tree == null:
		_wisdom_flush_queued = false
		return
	tree.create_timer(WISDOM_FLUSH_DELAY).timeout.connect(func():
		_wisdom_flush_queued = false
		push_wisdom_to_server()
	)


# Absolute write, not a delta - safe to retry, and it can never
# double-count if a previous flush actually landed but its reply was
# lost on the way back. (No-op while the API is disabled.)
func push_wisdom_to_server():
	if not ApiClient.API_ENABLED or user_id < 0:
		return
	ApiClient.update_me({
		"wisdom_points": wisdom,
		"levels_completed": max(0, max_level - 1),
		"games_played": games_played,
	})


# Pull the authoritative value back down. With the API disabled the
# local value already is the truth, so the callback just fires.
func refresh_wisdom_from_server(callback: Callable = Callable()):
	if not ApiClient.API_ENABLED or user_id < 0:
		if callback.is_valid():
			callback.call()
		return
	ApiClient.get_me(func(_s, _d, _e):
		if callback.is_valid():
			callback.call()
	)


# ---------------------------------------------------------------
# Monthly awards (Daily Challenge trophies)
# ---------------------------------------------------------------
# One trophy per calendar month. It stays in its LOCKED art until
# every single day of that month's daily challenge is completed; the
# moment the whole month is cleared it swaps to the unlocked art.
#   locked   -> res://images/award/awardGet/award{month}.png  (grey)
#   unlocked -> res://images/award/award{month}.png           (gold)
# {month} is 1-12, so September is award9.png in either folder.
#
# "YYYY-MM" -> bool. Worked out locally from `daily_completed` (see
# refresh_awards_local below) and persisted so the Profile screen can
# render the grid immediately on next launch.
var monthly_awards: Dictionary = {}


func award_image_path(month: int, unlocked: bool) -> String:
	var folder = "" if unlocked else "awardGet/"
	var path = "res://images/award/%saward%d.png" % [folder, month]
	if ResourceLoader.exists(path):
		return path
	# Art for this month not added yet - never leave the slot blank.
	return "res://images/award/%saward1.png" % folder


func month_key(year: int, month: int) -> String:
	return "%04d-%02d" % [year, month]


func is_month_award_unlocked(year: int, month: int) -> bool:
	return bool(monthly_awards.get(month_key(year, month), false))


func set_month_award(year: int, month: int, unlocked: bool):
	var key = month_key(year, month)
	if bool(monthly_awards.get(key, false)) == unlocked:
		return
	monthly_awards[key] = unlocked
	save_game()


# Re-derives every month of `year` from the locally stored daily
# challenge dates: a month is unlocked once EVERY one of its days is
# completed. Never downgrades a month that is already unlocked.
func refresh_awards_local(year: int):
	for m in range(1, 13):
		var complete = _is_month_fully_completed(year, m)
		if complete and not is_month_award_unlocked(year, m):
			monthly_awards[month_key(year, m)] = true
		elif not monthly_awards.has(month_key(year, m)):
			monthly_awards[month_key(year, m)] = false
	save_game()


# Only kept for when the backend is switched back on.
# Response shape expected from GET /api/user/awards?year=YYYY :
#   {"success": true, "awards": [{"month": "2026-09", "unlocked": true}, ...]}
# Also tolerates a bare {"awards": {"2026-09": true, ...}} map.
func apply_awards_payload(data: Dictionary):
	var awards = data.get("awards", null)
	if typeof(awards) == TYPE_ARRAY:
		for a in awards:
			if typeof(a) != TYPE_DICTIONARY:
				continue
			var key = str(a.get("month", ""))
			if key == "":
				continue
			monthly_awards[key] = bool(a.get("unlocked", a.get("completed", false)))
		save_game()
	elif typeof(awards) == TYPE_DICTIONARY:
		for key in awards.keys():
			monthly_awards[str(key)] = bool(awards[key])
		save_game()


# ---------------------------------------------------------------
# Daily challenges (stored locally)
# ---------------------------------------------------------------
# Every date the player has cleared, as "YYYY-MM-DD" strings. The
# calendar screen, the profile's "Daily challenges" stat and the monthly
# trophies are all derived from this one list.
var daily_completed: Array = []


func is_daily_completed(date: String) -> bool:
	return daily_completed.has(date)


# Completed dates inside one calendar month, e.g. (2026, 9).
func get_completed_dates_for_month(year: int, month: int) -> Array:
	var prefix = "%04d-%02d-" % [year, month]
	var out := []
	for d in daily_completed:
		if str(d).begins_with(prefix):
			out.append(str(d))
	return out


func get_daily_challenges_completed() -> int:
	return daily_completed.size()


func days_in_month(year: int, month: int) -> int:
	match month:
		2:
			var leap = (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
			return 29 if leap else 28
		4, 6, 9, 11:
			return 30
		_:
			return 31


func _is_month_fully_completed(year: int, month: int) -> bool:
	return get_completed_dates_for_month(year, month).size() >= days_in_month(year, month)


# Records a cleared daily challenge: stores the date, pays the wisdom
# bonus once, and unlocks that month's trophy if it was the last missing
# day. Returns false (and pays nothing) for a malformed date, a date in
# the future, or one that was already completed - so it is safe to call
# more than once for the same day.
func complete_daily_challenge_local(date: String) -> bool:
	var parts = date.split("-")
	if date.length() != 10 or parts.size() != 3:
		return false
	var now = Time.get_date_dict_from_system()
	var today = "%04d-%02d-%02d" % [now["year"], now["month"], now["day"]]
	if date > today or daily_completed.has(date):
		return false

	daily_completed.append(date)
	daily_completed.sort()
	award_wisdom(daily_challenge_wisdom_per)
	refresh_awards_local(int(parts[0]))   # also saves
	return true


# ---------------------------------------------------------------
# Random gift popup helpers
# ---------------------------------------------------------------
# Call once per cleared level ("level") or daily challenge ("daily").
# Returns true when the gift popup is due (every 2-3 clears).
func register_reward_progress(kind: String) -> bool:
	if not reward_counts.has(kind):
		return false
	if int(reward_targets.get(kind, 0)) <= 0:
		reward_targets[kind] = randi_range(REWARD_EVERY_MIN, REWARD_EVERY_MAX)
	reward_counts[kind] = int(reward_counts[kind]) + 1
	var due = int(reward_counts[kind]) >= int(reward_targets[kind])
	if due:
		reward_counts[kind] = 0
		reward_targets[kind] = randi_range(REWARD_EVERY_MIN, REWARD_EVERY_MAX)
	save_game()
	return due


# Random gift: hint, shuffle or back, 1 or 2 of it.
func roll_powerup_reward() -> Dictionary:
	var types = ["hint", "shuffle", "undo"]
	return {
		"type": types[randi() % types.size()],
		"amount": randi_range(REWARD_AMOUNT_MIN, REWARD_AMOUNT_MAX),
	}


func grant_powerup_reward(reward: Dictionary) -> void:
	var amount = int(reward.get("amount", 1))
	match str(reward.get("type", "hint")):
		"hint":
			hint_count += amount
		"shuffle":
			shuffle_count += amount
		"undo":
			undo_count += amount
	save_game()


# ---------------------------------------------------------------
# Crowns (Profile -> Collection)
# ---------------------------------------------------------------
# A crown is handed out every time the player passes a progress
# milestone - so the further they get, the more crowns their profile
# (and their leaderboard row) shows off. `level` below is how many
# levels must be COMPLETED to earn that crown, and the list order is
# also the crown's rank (index + 1), which is what the Collection grid
# prints under each one ("Crown rank 3").
# Art lives at res://images/crown/<id>.png.
# Edit this table to retune the milestones - nothing else needs changing.
const CROWNS := [
	{"id": "tulips",    "name": "Tulips",    "level": 10},
	{"id": "jasmine",   "name": "Jasmine",   "level": 30},
	{"id": "dahlia",    "name": "Dahlia",    "level": 60},
	{"id": "lotus",     "name": "Lotus",     "level": 100},
	{"id": "chamomile", "name": "Chamomile", "level": 150},
	{"id": "orchids",   "name": "Orchids",   "level": 220},
	{"id": "petunias",  "name": "Petunias",  "level": 300},
	{"id": "peonies",   "name": "Peonies",   "level": 400},
]

func crown_image_path(crown_id: String) -> String:
	return "res://images/crown/%s.png" % crown_id

func get_levels_completed() -> int:
	
	var local_done = max(0, max_level - 1)
	if not ApiClient.API_ENABLED:
		return local_done 
	return max(local_done, server_levels_completed)


func is_crown_unlocked(crown_id: String) -> bool:
	var done = get_levels_completed()
	for c in CROWNS:
		if c["id"] == crown_id:
			return done >= int(c["level"])
	return false


func get_crown_rank(crown_id: String) -> int:
	for i in range(CROWNS.size()):
		if CROWNS[i]["id"] == crown_id:
			return i + 1
	return 0


func get_unlocked_crowns() -> Array:
	var out := []
	for c in CROWNS:
		if get_levels_completed() >= int(c["level"]):
			out.append(c["id"])
	return out


# The best crown earned so far - this is the one drawn on the avatar
# in the Profile header and next to the player's leaderboard row.
func get_current_crown() -> String:
	var unlocked = get_unlocked_crowns()
	if unlocked.is_empty():
		return ""
	return unlocked[unlocked.size() - 1]


# Called right after a level is cleared. If passing that level crossed
# a milestone, the newly-earned crown id is returned (so GameScreen can
# celebrate it); otherwise "".
func check_crown_unlock(levels_completed_before: int, levels_completed_after: int) -> String:
	var earned := ""
	for c in CROWNS:
		var need = int(c["level"])
		if levels_completed_before < need and levels_completed_after >= need:
			earned = str(c["id"])
	# Crowns are derived from levels completed, so nothing needs storing
	# locally. Only reported to the backend when the API is switched on.
	if earned != "" and ApiClient.API_ENABLED:
		ApiClient.unlock_crown(earned)
	return earned


# ---------------------------------------------------------------
# Progress background (step-wise, replaces the Theme/API background)
# ---------------------------------------------------------------
# Every screen in the app shows the background of the chapter the
# player is currently on, and it advances step by step exactly like
# the cards on the Worlds screen:
#   levels  1- 4 -> bg1.png,  levels  5- 8 -> bg2.png,
#   levels  9-12 -> bg3.png,  levels 13-20 -> bg4.png, ...
# If GET /api/levels supplied a background_image for the chapter's
# first level, that URL is used instead of the local bgN.png, so
# artwork can still be swapped server-side without an app update.
func get_background_source_for_level(lvl: int) -> String:
	lvl = clampi(lvl, 1, max(1, TOTAL_LEVELS))
	var world_idx = get_world_index_for_level(lvl)
	var chapter_idx = get_chapter_index_for_level(world_idx, lvl)
	var chapter_start = get_chapter_range(world_idx, chapter_idx).x
	if level_design_by_number.has(chapter_start):
		var img = str(level_design_by_number[chapter_start].get("background_image", ""))
		if img != "":
			return img
	var path = get_chapter_background_path(world_idx, chapter_idx)
	if ResourceLoader.exists(path):
		return path
	return ""


# The background every screen outside GameScreen should show: the one
# for the chapter the player has progressed to.
func get_progress_background_source() -> String:
	return get_background_source_for_level(max_level)


# ---------------------------------------------------------------
# Portraits (local)
# ---------------------------------------------------------------
# The Edit Profile popup lists PORTRAITS (below) and `portrait` holds the
# player's currently selected portrait ID (e.g. "icon3"). The artwork is
# read from res://images/portrait/<id>.png (icon1.png, icon2.png, ...).
# Add or remove iconN.png files there and the picker follows - the list is
# built from whatever files exist, numbered 1, 2, 3... with no gaps.
# Until any image exists the UI draws a plain circle with the number.
# (`api_portraits` is unused in local mode; kept only for when the
# GET /api/portrait list is switched back on.)
var api_portraits: Array = []


func apply_portraits_payload(data: Dictionary):
	var items = data.get("data", [])
	if typeof(items) != TYPE_ARRAY or items.is_empty():
		return
	api_portraits = items


# Base folder the backend serves portrait art from. Used to turn a bare
# icon name back into a full, loadable image URL (see
# portrait_display_url below).
const PORTRAIT_IMAGE_BASE_URL := "https://tileclubgame.adinsignia.com/images/portrait/"


# Pulls the bare icon name (e.g. "icon1") out of a portrait value no
# matter what shape it's currently in: a plain name, a filename with
# extension, a full URL, or - the server-side bug we're working around
# here - a URL that got the "images/portrait/" folder prefixed onto it
# TWICE (e.g. ".../images/portrait/https://.../images/portrait/icon1.png").
# The real filename is always the last "/"-separated segment, so we just
# take that and strip its extension, regardless of how much duplicated
# prefix sits in front of it.
func portrait_short_name(value: String) -> String:
	if value == "":
		return ""
	var parts = value.split("/")
	var last = parts[parts.size() - 1] if parts.size() > 0 else value
	var dot = last.rfind(".")
	if dot > 0:
		last = last.substr(0, dot)
	return last


# The filename the backend actually wants in the "portrait" field when
# saving (confirmed via Postman: POST /api/user/me/update with
# portrait="icon2.png" -> response echoes back the full image URL).
# Unlike portrait_short_name() above, this KEEPS the ".png" extension -
# sending the bare name without it is what was silently failing to
# persist the change server-side.
func portrait_upload_name(value: String) -> String:
	var name = portrait_short_name(value)
	if name == "":
		return ""
	return name + ".png"


# The full, directly-loadable image URL for a portrait value, rebuilt
# fresh from just the icon name every time - so a value that comes back
# from the server bugged (double-prefixed, or just the bare name) still
# resolves to a working image instead of a broken avatar.
func portrait_display_url(value: String) -> String:
	var name = portrait_short_name(value)
	if name == "":
		return ""
	return PORTRAIT_IMAGE_BASE_URL + name + ".png"

var device_id: String = ""
const SAVE_PATH := "user://tileclub_save.json"

# ---------------------------------------------------------------
# Backend profile (tileclubgame.adinsignia.com)
# ---------------------------------------------------------------
# `user_id` / `auth_token` come back from POST /api/user/init and are
# then reused as "Authorization: Bearer <auth_token>" on every
# /api/user/{id}... call (see ApiClient.gd). Everything below is kept
# in the local save file too, so the app has a nickname/portrait/id to
# show immediately on next launch even before the init request (which
# happens over the network) has come back.
var user_id: int = -1
var auth_token: String = ""

# ---------------------------------------------------------------
# Google login (future) - see "Google login / cloud backup" below.
# ---------------------------------------------------------------
var google_logged_in: bool = false
var google_id: String = ""
var google_email: String = ""
# True after a Google login until the local data has actually been
# uploaded to the DB (nothing uploads yet - that comes with the backend).
var pending_cloud_sync: bool = false

# Cloud account (Google / Apple login) - see CloudSync.gd.
# account_provider is "" when playing as a guest, else "google" / "apple".
# cloud_revision is the last save-version received from the server (-1 = this
# device has never synced); it lets the server tell "same player, newer
# changes" apart from "two different devices" when merging.
var account_provider: String = ""
var account_email: String = ""
var cloud_revision: int = -1
var nickname: String = ""
var portrait: String = "mountain"  # server default before a player picks one
var country_code: String = ""
var country_name: String = ""
var is_online: bool = true
var games_played: int = 0

# Mirror of the latest values the *server* reported, used to render the
# Profile/Stats screen. Gameplay itself keeps using the local `wisdom`/
# `max_level` above (that's what's actually earned tile-by-tile); these
# are pushed up to the server via sync_stats_to_server() so the two
# stay in step.
var server_wisdom_points: int = 0
var server_levels_completed: int = 0
var server_games_played: int = 0
var server_daily_challenges_completed: int = 0
var server_created_at: String = ""

# Local fallback for "Playing since" if we've never successfully
# synced with the server yet (e.g. first ever launch, offline).
var first_launch_unix: float = 0.0

# Folder the portrait art lives in, and the ids found in it
# ("icon1", "icon2", ...). Filled by _build_local_portraits() at launch.
# Named like the backend's files (icon1.png ...) so nothing has to be
# renamed when the DB comes back. "mountain" is the default and isn't in
# the pickable grid.
const PORTRAIT_DIR := "res://images/portrait/"
var PORTRAITS := []


# Counts iconN.png files (N = 1, 2, 3, ... until one is missing). If the
# folder is empty, falls back to 16 placeholder slots so the picker isn't
# blank while art is still being added.
func _build_local_portraits():
	var list := []
	var i := 1
	while i <= 100 and ResourceLoader.exists(PORTRAIT_DIR + "icon%d.png" % i):
		list.append("icon%d" % i)
		i += 1
	if list.is_empty():
		for n in range(1, 17):
			list.append("icon%d" % n)
	PORTRAITS = list


# Accepts "icon3", "icon3.png" or a full URL (older saves / leaderboard
# rows from the backend) and always resolves to the same local file.
func get_portrait_image_path(portrait_id: String) -> String:
	return PORTRAIT_DIR + "%s.png" % portrait_short_name(portrait_id)


# Whatever shape a stored portrait value is in -> a clean portrait id.
func normalize_portrait(value: String) -> String:
	var id = portrait_short_name(value)
	if id == "" or not PORTRAITS.has(id):
		return "mountain"
	return id


func is_portrait_ready(portrait_id: String) -> bool:
	return ResourceLoader.exists(get_portrait_image_path(portrait_id))


# "14 days" style string for the Stats screen.
func get_playing_since_days() -> int:
	var start_unix := 0.0
	if ApiClient.API_ENABLED and server_created_at != "":
		# Server sends ISO-8601 like "2026-09-08T06:02:25.000000Z".
		# Time.get_unix_time_from_datetime_string() only understands
		# "YYYY-MM-DD HH:MM:SS", so strip the "T"/fractional
		# seconds/"Z" before handing it off.
		var clean = server_created_at.split(".")[0].replace("T", " ").replace("Z", "")
		start_unix = Time.get_unix_time_from_datetime_string(clean)
	if start_unix <= 0.0:
		start_unix = first_launch_unix
	if start_unix <= 0.0:
		return 0
	var now_unix = Time.get_unix_time_from_system()
	return max(0, int((now_unix - start_unix) / 86400.0))


# Best-effort push of the current local stats up to the server so the
# Profile/Stats screen (which reads the server's copy) reflects what
# just happened in-game. Never blocks gameplay - failures are ignored,
# the next successful sync will catch up.
func sync_stats_to_server():
	if not ApiClient.API_ENABLED or user_id < 0:
		return
	ApiClient.update_me({
		"wisdom_points": wisdom,
		"levels_completed": max(0, max_level - 1),
		"games_played": games_played,
	})

# ---------------------------------------------------------------
# Tilesets (Edit Tileset screen)
# ---------------------------------------------------------------
var selected_tileset: String = "default"


# ---------------------------------------------------------------
# Custom tileset (user ki gallery photos + custom/tile.png)
# ---------------------------------------------------------------
const CUSTOM_TILE_BASE := "res://images/tiles/tilesets/custom/base.png"
const CUSTOM_LAYER := "res://images/tiles/tilesets/custom/layer.png"
const CUSTOM_DIR := "user://custom_tiles/"
const CUSTOM_MIN := 9
const CUSTOM_MAX := 10
const CUSTOM_OUT_W := 800
# Layer base ke andar kitni upar baithe: 0 = bilkul upar, 0.5 = center. Kam = neeche zyada green dikhega.
const CUSTOM_LAYER_Y_FRAC := 0.3
# Photo tile ke andar kahan baithegi (tile ki width/height ka fraction).
# Rect2(x, y, w, h). Photo idhar-udhar lage to bas ye numbers badlo.
const CUSTOM_PHOTO_RECT := Rect2(0.11, 0.04, 0.78, 0.85)
const CUSTOM_PHOTO_CORNER := 0.12   # photo ke corner ki roundness (photo height ka fraction)

const CUSTOM_GLASS := true          # false = glass effect band
const CUSTOM_GLASS_SHEEN := 0.20    # diagonal chamak ki taqat (0 - 0.4)
const CUSTOM_GLASS_TOP := 0.12      # upar ke gloss ki taqat
const CUSTOM_GLASS_SHADOW := 0.30   # andar ke edge ka shadow
const CUSTOM_GLASS_EDGE := 0.40     # patli white glass line
const CUSTOM_PHOTO_BLEED := 0.03   # photo frame ke neeche kitni dabegi (window width ka fraction)

var custom_tile_paths: Array = []   # user://custom_tiles/tile_1.png ...
var _tile_tex_cache: Dictionary = {}


# res:// ya user:// dono ke liye "file hai ya nahi"
func tile_source_exists(path: String) -> bool:
	if path == "":
		return false
	if path.begins_with("user://"):
		return FileAccess.file_exists(path)
	return ResourceLoader.exists(path)


# res:// ya user:// dono ke liye texture load (user:// ka cache rakhta hai)
func load_tile_texture(path: String) -> Texture2D:
	if not path.begins_with("user://"):
		return load(path)
	if _tile_tex_cache.has(path):
		return _tile_tex_cache[path]
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	var tex := ImageTexture.create_from_image(img)
	_tile_tex_cache[path] = tex
	return tex


func _load_user_image(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)   # content:// URI par bhi chalta hai
	if bytes.size() < 12:
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if bytes[0] == 0x89 and bytes[1] == 0x50:
		err = img.load_png_from_buffer(bytes)
	elif bytes[0] == 0xFF and bytes[1] == 0xD8:
		err = img.load_jpg_from_buffer(bytes)
	elif bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[8] == 0x57:
		err = img.load_webp_from_buffer(bytes)
	else:
		err = img.load_jpg_from_buffer(bytes)
		if err != OK:
			err = img.load_png_from_buffer(bytes)
		if err != OK:
			err = img.load_webp_from_buffer(bytes)
	if err != OK or img.is_empty():
		return null
	return img

# Tile ka asli dikhne wala hissa (transparent padding / soft shadow chhodkar).
func _opaque_rect(img: Image) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	var minx := w
	var miny := h
	var maxx := -1
	var maxy := -1
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.8:
				minx = mini(minx, x)
				maxx = maxi(maxx, x)
				miny = mini(miny, y)
				maxy = maxi(maxy, y)
	if maxx < 0:
		return Rect2i(0, 0, w, h)
	return Rect2i(minx, miny, maxx - minx + 1, maxy - miny + 1)
	
	
# layer.png ka khali window (jahan photo dikhegi): center se char taraf scan karke.
func _hole_rect(img: Image) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	var cx := w / 2
	var cy := h / 2
	var l := cx
	while l > 0 and img.get_pixel(l, cy).a < 0.6:
		l -= 1
	var r := cx
	while r < w - 1 and img.get_pixel(r, cy).a < 0.6:
		r += 1
	var t := cy
	while t > 0 and img.get_pixel(cx, t).a < 0.6:
		t -= 1
	var b := cy
	while b < h - 1 and img.get_pixel(cx, b).a < 0.6:
		b += 1
	return Rect2i(l + 1, t + 1, r - l - 1, b - t - 1)
	
func _round_image_corners(img: Image, radius: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var r := int(ceil(radius))
	for cy in [0, h - r]:
		for cx in [0, w - r]:
			for y in range(r):
				for x in range(r):
					var px: int = cx + x
					var py: int = cy + y
					# corner circle ka center
					var ccx: float = (radius if cx == 0 else w - radius)
					var ccy: float = (radius if cy == 0 else h - radius)
					var inside_corner_zone: bool = (px < radius or px > w - radius) and (py < radius or py > h - radius)
					if not inside_corner_zone:
						continue
					var d := Vector2(px + 0.5, py + 0.5).distance_to(Vector2(ccx, ccy))
					var a := clampf(radius - d + 0.5, 0.0, 1.0)
					if a < 1.0:
						var c := img.get_pixel(px, py)
						c.a *= a
						img.set_pixel(px, py, c)


# Gallery se aayi photos -> tile.png ke upar compose -> user:// me save.
# Return: kitni tiles ban gayi. (CUSTOM_MIN se kam ho to purani custom tiles waisi hi rehti hain.)
func build_custom_tileset(paths: PackedStringArray) -> int:
	var base_tex := load(CUSTOM_TILE_BASE) as Texture2D
	if base_tex == null:
		push_warning("custom tile base missing: " + CUSTOM_TILE_BASE)
		return 0
	var base: Image = base_tex.get_image()
	if base.is_compressed():
		base.decompress()
	base.convert(Image.FORMAT_RGBA8)

	var out_w := CUSTOM_OUT_W
	var scale_k := float(out_w) / float(base.get_width())
	var out_h := int(round(float(base.get_height()) * scale_k))
	base.resize(out_w, out_h, Image.INTERPOLATE_LANCZOS)

	# layer.png: apne asli size (base jaisi scale) me, stretch nahi
	var layer: Image = null
	var layer_pos := Vector2i.ZERO
	var layer_tex := load(CUSTOM_LAYER) as Texture2D
	if layer_tex != null:
		layer = layer_tex.get_image()
		if layer.is_compressed():
			layer.decompress()
		layer.convert(Image.FORMAT_RGBA8)
		var lw := int(round(layer.get_width() * scale_k))
		var lh := int(round(layer.get_height() * scale_k))
		layer.resize(lw, lh, Image.INTERPOLATE_LANCZOS)
		layer_pos = Vector2i(
			int(round((out_w - lw) / 2.0)),
			int(round((out_h - lh) * CUSTOM_LAYER_Y_FRAC)))
	else:
		push_warning("custom layer missing: " + CUSTOM_LAYER)

	var vis := _opaque_rect(base)

	# photo ki jagah = layer ka window (base ke coordinates me) + thoda bleed
	var hole := Rect2i(0, 0, 0, 0)
	if layer != null:
		hole = _hole_rect(layer)
		hole.position += layer_pos
	if hole.size.x < 20 or hole.size.y < 20:
		hole = Rect2i(
			vis.position.x + int(vis.size.x * 0.10), vis.position.y + int(vis.size.y * 0.08),
			int(vis.size.x * 0.80), int(vis.size.y * 0.80))
		push_warning("layer hole not found, using fallback rect")
	var bleed := int(hole.size.x * CUSTOM_PHOTO_BLEED)
	var prect := hole.grow(bleed)
	var rw := prect.size.x
	var rh := prect.size.y
	var rx := prect.position.x
	var ry := prect.position.y
	var dst_ar := float(rw) / float(rh)

	var results: Array = []
	for p in paths:
		if results.size() >= CUSTOM_MAX:
			break
		var photo := _load_user_image(p)
		if photo == null:
			continue
		photo.convert(Image.FORMAT_RGBA8)
		var sw := photo.get_width()
		var sh := photo.get_height()
		var cw := sw
		var ch := sh
		if float(sw) / float(sh) > dst_ar:
			cw = int(sh * dst_ar)
		else:
			ch = int(sw / dst_ar)
		var crop := photo.get_region(Rect2i((sw - cw) / 2, (sh - ch) / 2, cw, ch))
		crop.resize(rw, rh, Image.INTERPOLATE_LANCZOS)

		# 1) base  2) photo  3) layer (frame)
		var tile_img: Image = base.duplicate()
		tile_img.blend_rect(crop, Rect2i(0, 0, rw, rh), Vector2i(rx, ry))
		if layer != null:
			tile_img.blend_rect(layer, Rect2i(0, 0, layer.get_width(), layer.get_height()), layer_pos)

		# base ke shape ke bahar kuch nahi dikhega
		for y in range(out_h):
			for x in range(out_w):
				var ba := base.get_pixel(x, y).a
				if ba < 1.0:
					var c := tile_img.get_pixel(x, y)
					c.a = minf(c.a, ba)
					tile_img.set_pixel(x, y, c)
		results.append(tile_img.get_region(vis))

	if results.size() < CUSTOM_MIN:
		return results.size()

	DirAccess.make_dir_recursive_absolute(CUSTOM_DIR)
	var d := DirAccess.open(CUSTOM_DIR)
	if d:
		for f in d.get_files():
			d.remove(f)
	var saved: Array = []
	for i in range(results.size()):
		var path := CUSTOM_DIR + "tile_%d.png" % (i + 1)
		if (results[i] as Image).save_png(path) == OK:
			saved.append(path)
	_tile_tex_cache.clear()
	if saved.size() < CUSTOM_MIN:
		return saved.size()
	custom_tile_paths = saved
	save_game()
	return saved.size()
	
const DEFAULT_TILE_IMAGES := [
	"res://images/tiles/tilesets/main/tile1.png",
	"res://images/tiles/tilesets/main/tile2.png",
	"res://images/tiles/tilesets/main/tile3.png",
	"res://images/tiles/tilesets/main/tile4.png",
	"res://images/tiles/tilesets/main/tile5.png",
	"res://images/tiles/tilesets/main/tile6.png",
	"res://images/tiles/tilesets/main/tile7.png",
	"res://images/tiles/tilesets/main/tile8.png",
	"res://images/tiles/tilesets/main/tile9.png",
	"res://images/tiles/tilesets/main/tile10.png",
]

var TILESETS := [
	{"id": "default", "name": "ORIGINAL TILESET", "price": 0},
	{"id": "animals", "name": "ANIMALS TILESET", "price": 0},
	{"id": "country", "name": "COUNTRY FLAGS TILESET", "price": 0},
	{"id": "mahjong", "name": "MAHJONG TILESET", "price": 0},
	{"id": "candy", "name": "CANDY TILESET", "price": 0},
	{"id": "fruit", "name": "FRUIT TILESET", "price": 0},
	{"id": "custom", "name": "CUSTOM TILESET", "price": 0},
]

const TILESET_TILE_BG := {
	"mahjong": Color(0.95, 0.88, 0.7),
}

const TILESET_GAME_BG := {
	"default": "res://images/backgrounds/miantile.png",
	"candy": "res://images/backgrounds/candy.png",
	"country": "res://images/backgrounds/county.png",
	"mahjong": "res://images/backgrounds/mahjong.png",
	"animals": "res://images/backgrounds/animal.png",
	"fruit": "res://images/backgrounds/fruitbg.png",
}

func get_game_background_path() -> String:
	var id = selected_tileset if is_tileset_ready(selected_tileset) else "default"
	return TILESET_GAME_BG.get(id, TILESET_GAME_BG["default"])

func get_tileset_tile_bg(tileset_id: String) -> Color:
	return TILESET_TILE_BG.get(tileset_id, Color(1, 1, 1))

# ---------------------------------------------------------------
# Tilesets from the API (GET /api/tiles)
# ---------------------------------------------------------------
var api_tileset_urls: Dictionary = {}

const API_CATEGORY_TO_TILESET := {
	"animales": "animals",
	"candy": "candy",
	"country": "country",
	"mahjong": "mahjong",
	"original": "default",
}

const ORIGINAL_TILE_ORDER := ["cherry", "lemon", "watermelon", "tulip", "bell", "drop", "lightning", "balloon", "popsicle", "kiwi"]

func apply_tiles_payload(data: Dictionary):
	var items = data.get("data", [])
	if typeof(items) != TYPE_ARRAY or items.is_empty():
		return

	var numbered: Dictionary = {}   # category -> {n: url}
	var named: Dictionary = {}      # category -> {fruit_name: url}

	for item in items:
		var name = str(item.get("name", ""))
		var image = str(item.get("image", ""))
		if name == "" or image == "":
			continue
		var sp = name.find(" ")
		if sp <= 0:
			continue
		var category = name.substr(0, sp)
		var rest = name.substr(sp + 1)
		if rest.begins_with("tile_"):
			var idx = int(rest.substr(5))
			if not numbered.has(category):
				numbered[category] = {}
			numbered[category][idx] = image
		else:
			if not named.has(category):
				named[category] = {}
			named[category][rest] = image

	var new_urls: Dictionary = {}

	for category in numbered.keys():
		var tileset_id = API_CATEGORY_TO_TILESET.get(category, category)
		var ordered := []
		var ok = true
		for i in range(1, 11):
			if numbered[category].has(i):
				ordered.append(numbered[category][i])
			else:
				ok = false
				break
		if ok:
			new_urls[tileset_id] = ordered

	for category in named.keys():
		var tileset_id = API_CATEGORY_TO_TILESET.get(category, category)
		var ordered := []
		var ok = true
		for stem in ORIGINAL_TILE_ORDER:
			if named[category].has(stem):
				ordered.append(named[category][stem])
			else:
				ok = false
				break
		if ok:
			new_urls[tileset_id] = ordered

	if not new_urls.is_empty():
		api_tileset_urls = new_urls

func get_active_tile_image_urls() -> Array:
	if selected_tileset == "default":
		return []
	return api_tileset_urls.get(selected_tileset, [])


# ---------------------------------------------------------------
# Special tiles (sp1.png, sp2.png, ...)   <<< NEW
# ---------------------------------------------------------------
# Har 5 level complete hone par ek aur normal tile type ki image sp image se
# replace ho jati hai. Tile type same rehta hai, sirf image badalti hai,
# isliye 3-match logic aur level solvability nahi tootte.
#   Level  1-5  -> 0 special
#   Level  6-10 -> sp1
#   Level 11-15 -> sp1 + sp2   ... aur aage isi tarah
const SPECIAL_EVERY_LEVELS := 5
const SPECIAL_TILE_DIR := "res://images/tiles/tilesets/main/"   # sp1.png, sp2.png yahan rakho (apna folder likh sakte ho)
const SPECIAL_ONLY_DEFAULT_TILESET := false   # true = sirf ORIGINAL tileset par special tiles aayengi
const SPECIAL_MAX_TYPES := 9                  # kam se kam 1 normal type hamesha bachi rahe

var _special_paths_cache: Array = []
var _special_paths_ready := false
const SPECIAL_LOOP := true 

func get_special_tile_paths() -> Array:
	if _special_paths_ready:
		return _special_paths_cache
	var out := []
	var i := 1
	while i <= 10 and ResourceLoader.exists(SPECIAL_TILE_DIR + "sp%d.png" % i):
		out.append(SPECIAL_TILE_DIR + "sp%d.png" % i)
		i += 1
	_special_paths_cache = out
	_special_paths_ready = true
	return out


# Level `lvl` khelte waqt kitni special types active hain.
func get_special_index(lvl: int) -> int:
	if SPECIAL_ONLY_DEFAULT_TILESET and selected_tileset != "default":
		return -1
	var paths = get_special_tile_paths()
	if paths.is_empty():
		return -1
	var stage = maxi(0, lvl - 1) / SPECIAL_EVERY_LEVELS   # 0 = level 1-5, 1 = level 6-10 ...
	if stage < 1:
		return -1
	var idx = stage - 1
	if idx >= paths.size():
		if not SPECIAL_LOOP:
			return -1
		idx = idx % paths.size()
	return idx


func get_tileset_preview_sources(tileset_id: String, count: int = 5) -> Array:
	if tileset_id == "default":
		return DEFAULT_TILE_IMAGES.slice(0, count)
	if tileset_id == "custom":
		if is_tileset_ready("custom"):
			return custom_tile_paths.slice(0, count)
		var ph := []
		for i in range(count):
			ph.append(CUSTOM_TILE_BASE)   # abhi photos nahi: plain white tile dikhao
		return ph
	var urls: Array = api_tileset_urls.get(tileset_id, [])
	if urls.size() >= count:
		return urls.slice(0, count)
	if is_tileset_ready(tileset_id):
		return get_tileset_image_paths(tileset_id).slice(0, count)
	return DEFAULT_TILE_IMAGES.slice(0, count)

func _tileset_folder(tileset_id: String) -> String:
	return "res://images/tiles/tilesets/%s" % tileset_id

func get_tileset_image_paths(tileset_id: String) -> Array:
	if tileset_id == "default" or tileset_id == "":
		return DEFAULT_TILE_IMAGES.duplicate()
	if tileset_id == "custom":
		return custom_tile_paths.duplicate()
	var folder = _tileset_folder(tileset_id)
	var paths = []
	for i in range(1, DEFAULT_TILE_IMAGES.size() + 1):
		paths.append("%s/tile_%d.png" % [folder, i])
	return paths

func is_tileset_ready(tileset_id: String) -> bool:
	if tileset_id == "default":
		return true
	if tileset_id == "custom":
		if custom_tile_paths.size() < CUSTOM_MIN:
			return false
		for p in custom_tile_paths:
			if not FileAccess.file_exists(str(p)):
				return false
		return true
	if api_tileset_urls.get(tileset_id, []).size() >= DEFAULT_TILE_IMAGES.size():
		return true
	for path in get_tileset_image_paths(tileset_id):
		if not ResourceLoader.exists(path):
			return false
	return true

func get_active_tile_images() -> Array:
	if is_tileset_ready(selected_tileset):
		return get_tileset_image_paths(selected_tileset)
	return DEFAULT_TILE_IMAGES.duplicate()

# ---------------------------------------------------------------
# Worlds / Chapters (progress map)
# ---------------------------------------------------------------

const LOCAL_TOTAL_LEVELS := 2600
var TOTAL_LEVELS := 2600

var WORLDS := [
	{"name": "THE START", "levels": 12, "chapter_len": 4, "color": Color(0.15, 0.75, 0.65)},
	{"name": "RISE", "levels": 68, "chapter_len": 8, "color": Color(0.95, 0.65, 0.25)},
	{"name": "UNITED STATES", "levels": 80, "chapter_len": 10, "color": Color(0.55, 0.2, 0.5)},
	{"name": "JAPAN", "levels": 80, "chapter_len": 10, "color": Color(0.25, 0.7, 0.4)},
	{"name": "BRAZIL", "levels": 200, "chapter_len": 10, "color": Color(0.75, 0.52, 0.30)},
	{"name": "FRANCE", "levels": 200, "chapter_len": 10, "color": Color(0.75, 0.74, 0.30)},
	{"name": "ITALY", "levels": 200, "chapter_len": 10, "color": Color(0.54, 0.75, 0.30)},
	{"name": "EGYPT", "levels": 200, "chapter_len": 10, "color": Color(0.31, 0.75, 0.30)},
	{"name": "INDIA", "levels": 200, "chapter_len": 10, "color": Color(0.30, 0.75, 0.51)},
	{"name": "CHINA", "levels": 200, "chapter_len": 10, "color": Color(0.30, 0.75, 0.74)},
	{"name": "GERMANY", "levels": 200, "chapter_len": 10, "color": Color(0.30, 0.54, 0.75)},
	{"name": "MEXICO", "levels": 200, "chapter_len": 10, "color": Color(0.30, 0.32, 0.75)},
	{"name": "KOREA", "levels": 200, "chapter_len": 10, "color": Color(0.51, 0.30, 0.75)},
	{"name": "AUSTRALIA", "levels": 200, "chapter_len": 10, "color": Color(0.73, 0.30, 0.75)},
	{"name": "CANADA", "levels": 200, "chapter_len": 10, "color": Color(0.75, 0.30, 0.54)},
	{"name": "SPAIN", "levels": 160, "chapter_len": 10, "color": Color(0.75, 0.30, 0.32)},
]

# Untouched copy of the built-in world list (never modified at runtime).
const DEFAULT_WORLDS := [
	{"name": "THE START", "levels": 12, "chapter_len": 4, "color": Color(0.15, 0.75, 0.65)},
	{"name": "RISE", "levels": 68, "chapter_len": 8, "color": Color(0.95, 0.65, 0.25)},
	{"name": "UNITED STATES", "levels": 80, "chapter_len": 10, "color": Color(0.55, 0.2, 0.5)},
	{"name": "JAPAN", "levels": 80, "chapter_len": 10, "color": Color(0.25, 0.7, 0.4)},
	{"name": "BRAZIL", "levels": 200, "chapter_len": 10, "color": Color(0.75, 0.52, 0.30)},
	{"name": "FRANCE", "levels": 200, "chapter_len": 10, "color": Color(0.75, 0.74, 0.30)},
	{"name": "ITALY", "levels": 200, "chapter_len": 10, "color": Color(0.54, 0.75, 0.30)},
	{"name": "EGYPT", "levels": 200, "chapter_len": 10, "color": Color(0.31, 0.75, 0.30)},
	{"name": "INDIA", "levels": 200, "chapter_len": 10, "color": Color(0.30, 0.75, 0.51)},
	{"name": "CHINA", "levels": 200, "chapter_len": 10, "color": Color(0.30, 0.75, 0.74)},
	{"name": "GERMANY", "levels": 200, "chapter_len": 10, "color": Color(0.30, 0.54, 0.75)},
	{"name": "MEXICO", "levels": 200, "chapter_len": 10, "color": Color(0.30, 0.32, 0.75)},
	{"name": "KOREA", "levels": 200, "chapter_len": 10, "color": Color(0.51, 0.30, 0.75)},
	{"name": "AUSTRALIA", "levels": 200, "chapter_len": 10, "color": Color(0.73, 0.30, 0.75)},
	{"name": "CANADA", "levels": 200, "chapter_len": 10, "color": Color(0.75, 0.30, 0.54)},
	{"name": "SPAIN", "levels": 160, "chapter_len": 10, "color": Color(0.75, 0.30, 0.32)},
]

func dict_copy_world(w: Dictionary, level_count: int) -> Dictionary:
	return {
		"name": w["name"],
		"levels": level_count,
		"chapter_len": w["chapter_len"],
		"color": w["color"],
	}

var levels_loaded_from_server := false

const USE_SERVER_LEVELS := false
var level_design_by_number: Dictionary = {}

func apply_levels_payload(data: Dictionary):
	var worlds = data.get("worlds", [])
	if typeof(worlds) != TYPE_ARRAY or worlds.is_empty():
		return

	var new_worlds := []
	level_design_by_number.clear()

	for w in worlds:
		var levels_list = w.get("levels", [])
		new_worlds.append({
			"name": str(w.get("name", "WORLD")),
			"levels": levels_list.size(),
			"chapter_len": max(1, int(w.get("chapter_len", 8))),
			"color": Color.html(str(w.get("color", "#268F5C"))),
		})
		for l in levels_list:
			var number = int(l.get("number", 0))
			if number <= 0:
				continue
			level_design_by_number[number] = {
				"grid_size": int(l.get("grid_size", 4)),
				"layer_count": int(l.get("layer_count", 2)),
				"shape_id": str(l.get("shape_id", "pyramid")),
				"background_image": str(l.get("background_image", "")),
			}

	if new_worlds.is_empty():
		return

	var server_total := 0
	for sw in new_worlds:
		server_total += int(sw["levels"])
	if server_total < LOCAL_TOTAL_LEVELS:
		var cursor := 0
		for dw in DEFAULT_WORLDS:
			var w_start = cursor + 1
			var w_end = cursor + int(dw["levels"])
			cursor = w_end
			if w_end <= server_total:
				continue
			var from_level = max(w_start, server_total + 1)
			var rest = dict_copy_world(dw, w_end - from_level + 1)
			new_worlds.append(rest)
			server_total = w_end

	WORLDS = new_worlds
	TOTAL_LEVELS = max(server_total, int(data.get("total_levels", 0)))
	levels_loaded_from_server = true


func get_world_count() -> int:
	return WORLDS.size()


# 1-indexed inclusive level range covered by world `idx` (0-based).
func get_world_range(idx: int) -> Vector2i:
	var start = 1
	for i in range(idx):
		start += WORLDS[i]["levels"]
	return Vector2i(start, start + WORLDS[idx]["levels"] - 1)


func get_world_index_for_level(lvl: int) -> int:
	for i in range(WORLDS.size()):
		var r = get_world_range(i)
		if lvl >= r.x and lvl <= r.y:
			return i
	return WORLDS.size() - 1


func is_world_unlocked(idx: int) -> bool:
	return max_level >= get_world_range(idx).x


# How many chapter (background) cards a world is split into.
func get_world_chapter_count(idx: int) -> int:
	var w = WORLDS[idx]
	return int(ceil(float(w["levels"]) / float(w["chapter_len"])))

func get_chapter_range(world_idx: int, chapter_idx: int) -> Vector2i:
	var w = WORLDS[world_idx]
	var world_start = get_world_range(world_idx).x
	var start = world_start + chapter_idx * int(w["chapter_len"])
	var end = min(start + int(w["chapter_len"]) - 1, get_world_range(world_idx).y)
	return Vector2i(start, end)

func get_chapter_index_for_level(world_idx: int, lvl: int) -> int:
	var count = get_world_chapter_count(world_idx)
	for i in range(count):
		var r = get_chapter_range(world_idx, i)
		if lvl >= r.x and lvl <= r.y:
			return i
	return count - 1

func is_chapter_unlocked(world_idx: int, chapter_idx: int) -> bool:
	return max_level >= get_chapter_range(world_idx, chapter_idx).x

func is_level_unlocked(lvl: int) -> bool:
	return lvl <= max_level

func get_flat_chapter_index(world_idx: int, chapter_idx: int) -> int:
	var flat = 0
	for i in range(world_idx):
		flat += get_world_chapter_count(i)
	return flat + chapter_idx

const BG_IMAGE_EXTENSIONS := ["png", "jpg", "jpeg"]

var _bg_count_cache := -1

func _get_background_count() -> int:
	if _bg_count_cache >= 0:
		return _bg_count_cache
	var n := 0
	while true:
		var found := false
		for ext in BG_IMAGE_EXTENSIONS:
			if ResourceLoader.exists("res://images/backgrounds/bg%d.%s" % [n + 1, ext]):
				found = true
				break
		if not found:
			break
		n += 1
	_bg_count_cache = max(n, 1)
	return _bg_count_cache


func get_chapter_background_path(world_idx: int, chapter_idx: int) -> String:
	var n = (get_flat_chapter_index(world_idx, chapter_idx) % _get_background_count()) + 1
	for ext in BG_IMAGE_EXTENSIONS:
		var path = "res://images/backgrounds/bg%d.%s" % [n, ext]
		if ResourceLoader.exists(path):
			return path
	push_warning("No chapter background found for bg%d (.png/.jpg/.jpeg all missing)" % n)

	return "res://images/backgrounds/bg%d.png" % n


func get_current_background_path() -> String:
	var world_idx = get_world_index_for_level(max_level)
	var chapter_idx = get_chapter_index_for_level(world_idx, max_level)
	var path = get_chapter_background_path(world_idx, chapter_idx)
	if ResourceLoader.exists(path):
		return path
	return ""

const LEVEL_SHAPES := LevelShapes.SHAPES

func get_level_layout(lvl: int) -> Dictionary:
	if level_design_by_number.has(lvl):
		var d = level_design_by_number[lvl]
		return {
			"grid_size": d["grid_size"],
			"layer_count": d["layer_count"],
			"shape_id": d["shape_id"],
			"organic_seed": lvl * 104729,
		}
	return LevelShapes.get_layout_for_level(lvl)


func shape_contains(shape_id: String, size: int, col: int, row: int) -> bool:
	return LevelShapes.shape_contains_base(shape_id, size, col, row)

func _ready():
	device_id = _get_device_id()
	_build_local_portraits()   # before _load_game(): saved portraits are validated against it
	_load_game()
	if first_launch_unix <= 0.0:
		first_launch_unix = Time.get_unix_time_from_system()
	_init_local_profile()
	_build_local_backgrounds()
	save_game()

	if ApiClient.API_ENABLED:
		_start_remote_sync()

func _start_remote_sync():
	ApiClient.init_user()
	if USE_SERVER_LEVELS:
		ApiClient.get_levels(func(success, data, _err):
			if success:
				apply_levels_payload(data)
		)
	ApiClient.get_backgrounds(func(success, data, _err):
		if success:
			apply_backgrounds_payload(data)
			RemoteAssets.get_texture(get_selected_background_url(), func(_tex): pass)
	)
	ApiClient.get_tiles(func(success, data, _err):
		if success:
			apply_tiles_payload(data)
	)
	ApiClient.get_portraits(func(success, data, _err):
		if success:
			apply_portraits_payload(data)
	)
	var this_year = Time.get_date_dict_from_system()["year"]
	ApiClient.get_awards(this_year, func(success, data, _err):
		if success:
			apply_awards_payload(data)
	)

func _init_local_profile():
	if nickname == "":
		nickname = "Guest%04d" % (absi(device_id.hash()) % 10000)
	portrait = normalize_portrait(portrait)
	if country_code == "":
		_detect_local_country()


# Best-effort country from the phone's locale ("en_IN" / "en-IN" -> IN).
const COUNTRY_NAMES := {
	"IN": "India", "US": "United States", "GB": "United Kingdom", "CA": "Canada",
	"AU": "Australia", "DE": "Germany", "FR": "France", "IT": "Italy",
	"ES": "Spain", "BR": "Brazil", "MX": "Mexico", "JP": "Japan",
	"KR": "South Korea", "CN": "China", "EG": "Egypt", "RU": "Russia",
	"ID": "Indonesia", "PK": "Pakistan", "BD": "Bangladesh", "NP": "Nepal",
	"LK": "Sri Lanka", "AE": "United Arab Emirates", "SA": "Saudi Arabia",
	"NL": "Netherlands", "TR": "Turkey", "ZA": "South Africa", "NG": "Nigeria",
	"PH": "Philippines", "TH": "Thailand", "VN": "Vietnam", "SG": "Singapore",
}

func _detect_local_country():
	var loc = OS.get_locale().replace("-", "_")
	var parts = loc.split("_")
	var region = ""
	for i in range(1, parts.size()):
		if parts[i].length() == 2 and parts[i] == parts[i].to_upper():
			region = parts[i]
			break
	if region == "":
		return
	country_code = region
	country_name = COUNTRY_NAMES.get(region, region)

func _get_device_id() -> String:
	if Engine.has_singleton("TCDeviceId"):
		var plugin = Engine.get_singleton("TCDeviceId")
		var keychain_id = plugin.get_device_id()
		if keychain_id != "":
			return keychain_id

	var id = OS.get_unique_id()
	if id != "":
		return id

	var id_path = "user://device_id.txt"
	if FileAccess.file_exists(id_path):
		var f = FileAccess.open(id_path, FileAccess.READ)
		var saved_id = f.get_as_text().strip_edges()
		f.close()
		if saved_id != "":
			return saved_id

	var new_id = "dev_" + str(Time.get_unix_time_from_system()) + "_" + str(randi())
	var fw = FileAccess.open(id_path, FileAccess.WRITE)
	fw.store_string(new_id)
	fw.close()
	return new_id


# ---------------------------------------------------------------
# Save / load
# ---------------------------------------------------------------

func _load_game():
	if not FileAccess.file_exists(SAVE_PATH):
		save_game()
		return

	var f = FileAccess.open(SAVE_PATH, FileAccess.READ)
	var text = f.get_as_text()
	f.close()

	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	if parsed.get("device_id", "") != device_id:
		return

	level = int(parsed.get("level", 1))
	max_level = int(parsed.get("max_level", level))
	if max_level < level:
		max_level = level
	coins = int(parsed.get("coins", coins))
	wisdom = int(parsed.get("wisdom", wisdom))
	hint_count = int(parsed.get("hint_count", hint_count))
	shuffle_count = int(parsed.get("shuffle_count", shuffle_count))
	undo_count = int(parsed.get("undo_count", undo_count))
	var rc = parsed.get("reward_counts", null)
	if typeof(rc) == TYPE_DICTIONARY:
		reward_counts = {"level": int(rc.get("level", 0)), "daily": int(rc.get("daily", 0))}
	var rt = parsed.get("reward_targets", null)
	if typeof(rt) == TYPE_DICTIONARY:
		reward_targets = {"level": int(rt.get("level", 0)), "daily": int(rt.get("daily", 0))}
	ads_removed = bool(parsed.get("ads_removed", false))
	music_on = bool(parsed.get("music_on", true))
	sfx_on = bool(parsed.get("sfx_on", true))
	vibration_on = bool(parsed.get("vibration_on", true))
	blast_mode = bool(parsed.get("blast_mode", false))
	selected_tileset = str(parsed.get("selected_tileset", "default"))
	var saved_custom = parsed.get("custom_tile_paths", [])
	custom_tile_paths = []
	if typeof(saved_custom) == TYPE_ARRAY:
		for p in saved_custom:
			custom_tile_paths.append(str(p))
	selected_background_id = int(parsed.get("selected_background_id", -1))

	user_id = int(parsed.get("user_id", -1))
	auth_token = str(parsed.get("auth_token", ""))
	nickname = str(parsed.get("nickname", ""))
	portrait = normalize_portrait(str(parsed.get("portrait", "mountain")))
	country_code = str(parsed.get("country_code", ""))
	country_name = str(parsed.get("country_name", ""))
	is_online = bool(parsed.get("is_online", true))
	games_played = int(parsed.get("games_played", 0))
	server_wisdom_points = int(parsed.get("server_wisdom_points", 0))
	server_levels_completed = int(parsed.get("server_levels_completed", 0))
	server_games_played = int(parsed.get("server_games_played", 0))
	server_daily_challenges_completed = int(parsed.get("server_daily_challenges_completed", 0))
	server_created_at = str(parsed.get("server_created_at", ""))
	first_launch_unix = float(parsed.get("first_launch_unix", 0.0))
	var saved_awards = parsed.get("monthly_awards", {})
	if typeof(saved_awards) == TYPE_DICTIONARY:
		monthly_awards = saved_awards
	var saved_daily = parsed.get("daily_completed", [])
	if typeof(saved_daily) == TYPE_ARRAY:
		daily_completed = []
		for d in saved_daily:
			daily_completed.append(str(d))
	var saved_mw = parsed.get("monthly_wisdom", {})
	if typeof(saved_mw) == TYPE_DICTIONARY:
		monthly_wisdom = saved_mw
	google_logged_in = bool(parsed.get("google_logged_in", false))
	google_id = str(parsed.get("google_id", ""))
	google_email = str(parsed.get("google_email", ""))
	pending_cloud_sync = bool(parsed.get("pending_cloud_sync", false))
	account_provider = str(parsed.get("account_provider", ""))
	account_email = str(parsed.get("account_email", ""))
	cloud_revision = int(parsed.get("cloud_revision", -1))

	if coins == 55 and wisdom == 374 and max_level <= 1 and games_played == 0 and daily_completed.is_empty():
		coins = 0
		wisdom = 0
		monthly_wisdom = {}
		
func save_game():
	var data = {
		"device_id": device_id,
		"level": level,
		"max_level": max_level,
		"coins": coins,
		"wisdom": wisdom,
		"hint_count": hint_count,
		"blast_mode": blast_mode,
		"shuffle_count": shuffle_count,
		"undo_count": undo_count,
		"reward_counts": reward_counts,
		"reward_targets": reward_targets,
		"ads_removed": ads_removed,
		"music_on": music_on,
		"sfx_on": sfx_on,
		"vibration_on": vibration_on,
		"selected_tileset": selected_tileset,
		"custom_tile_paths": custom_tile_paths,
		"selected_background_id": selected_background_id,
		"user_id": user_id,
		"auth_token": auth_token,
		"nickname": nickname,
		"portrait": portrait,
		"country_code": country_code,
		"country_name": country_name,
		"is_online": is_online,
		"games_played": games_played,
		"server_wisdom_points": server_wisdom_points,
		"server_levels_completed": server_levels_completed,
		"server_games_played": server_games_played,
		"server_daily_challenges_completed": server_daily_challenges_completed,
		"server_created_at": server_created_at,
		"first_launch_unix": first_launch_unix,
		"monthly_awards": monthly_awards,
		"daily_completed": daily_completed,
		"monthly_wisdom": monthly_wisdom,
		"google_logged_in": google_logged_in,
		"google_id": google_id,
		"google_email": google_email,
		"pending_cloud_sync": pending_cloud_sync,
		"account_provider": account_provider,
		"account_email": account_email,
		"cloud_revision": cloud_revision,
	}
	var f = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()

	# Logged-in players: schedule an upload of the new save (debounced).
	var cloud = get_node_or_null("/root/CloudSync")
	if cloud != null:
		cloud.queue_sync()

# Everything worth backing up, in one dictionary.
func build_backup_payload() -> Dictionary:
	return {
		"device_id": device_id,
		"google_id": google_id,
		"google_email": google_email,
		"nickname": nickname,
		"portrait": portrait,
		"country_code": country_code,
		"level": level,
		"max_level": max_level,
		"levels_completed": get_levels_completed(),
		"coins": coins,
		"wisdom": wisdom,
		"monthly_wisdom": monthly_wisdom,
		"games_played": games_played,
		"hint_count": hint_count,
		"shuffle_count": shuffle_count,
		"undo_count": undo_count,
		"selected_tileset": selected_tileset,
		"daily_completed": daily_completed,
		"monthly_awards": monthly_awards,
		"crowns": get_unlocked_crowns(),
		"first_launch_unix": first_launch_unix,
	}


# profile: {"id": "...", "email": "...", "name": "..."} from the Google
# sign-in plugin.
func on_google_login(profile: Dictionary):
	google_logged_in = true
	google_id = str(profile.get("id", ""))
	google_email = str(profile.get("email", ""))
	var g_name = str(profile.get("name", ""))
	if g_name != "" and nickname.begins_with("Guest"):
		nickname = g_name.substr(0, 20)
	pending_cloud_sync = true
	save_game()
	# TODO(backend): POST build_backup_payload() here once the DB endpoint
	# exists, then clear pending_cloud_sync on success.



# ---------------------------------------------------------------
# Cloud save (Google / Apple account) - used by CloudSync.gd
# ---------------------------------------------------------------
# Everything that is stored in the database, in the shape the Laravel
# POST /api/progress/sync endpoint expects.
func build_cloud_payload() -> Dictionary:
	return {
		"profile": {
			"nickname": nickname,
			"portrait": portrait_upload_name(portrait),
			"country_code": country_code,
			"country_name": country_name,
		},
		"progress": {
			"level": level,
			"max_level": max_level,
			"levels_completed": get_levels_completed(),
			"games_played": games_played,
			"coins": coins,
			"wisdom": wisdom,
			"hint_count": hint_count,        # "magic"
			"shuffle_count": shuffle_count,
			"undo_count": undo_count,        # "back"
			"ads_removed": ads_removed,
			"selected_tileset": selected_tileset,
			"selected_background_id": selected_background_id,
			"music_on": music_on,
			"sfx_on": sfx_on,
			"vibration_on": vibration_on,
			"first_launch_unix": first_launch_unix,
		},
		"daily_completed": daily_completed,
		"monthly_wisdom": monthly_wisdom,
		"monthly_awards": monthly_awards,
	}


# Replace the local save with the (merged) snapshot the server returned.
func apply_cloud_snapshot(snap: Dictionary):
	var cloud = get_node_or_null("/root/CloudSync")
	if cloud != null:
		cloud.applying_snapshot = true

	var p = snap.get("progress", {})
	if typeof(p) == TYPE_DICTIONARY:
		max_level = maxi(1, int(p.get("max_level", max_level)))
		level = clampi(int(p.get("level", level)), 1, max_level)
		coins = maxi(0, int(p.get("coins", coins)))
		wisdom = maxi(0, int(p.get("wisdom", wisdom)))
		hint_count = maxi(0, int(p.get("hint_count", hint_count)))
		shuffle_count = maxi(0, int(p.get("shuffle_count", shuffle_count)))
		undo_count = maxi(0, int(p.get("undo_count", undo_count)))
		games_played = maxi(0, int(p.get("games_played", games_played)))
		ads_removed = bool(p.get("ads_removed", ads_removed))
		selected_tileset = str(p.get("selected_tileset", selected_tileset))
		selected_background_id = int(p.get("selected_background_id", selected_background_id))
		music_on = bool(p.get("music_on", music_on))
		sfx_on = bool(p.get("sfx_on", sfx_on))
		vibration_on = bool(p.get("vibration_on", vibration_on))
		var fl = float(p.get("first_launch_unix", 0.0))
		if fl > 0.0 and (first_launch_unix <= 0.0 or fl < first_launch_unix):
			first_launch_unix = fl

	var prof = snap.get("profile", {})
	if typeof(prof) == TYPE_DICTIONARY:
		var nn = prof.get("nickname", "")
		if typeof(nn) == TYPE_STRING and nn != "":
			nickname = nn
		var pt = prof.get("portrait", "")
		if typeof(pt) == TYPE_STRING and pt != "":
			portrait = normalize_portrait(pt)
		var cc = prof.get("country_code", "")
		if typeof(cc) == TYPE_STRING and cc != "":
			country_code = cc
		var cn = prof.get("country_name", "")
		if typeof(cn) == TYPE_STRING and cn != "":
			country_name = cn

	var dc = snap.get("daily_completed", null)
	if typeof(dc) == TYPE_ARRAY:
		daily_completed = []
		for d in dc:
			daily_completed.append(str(d))

	var mw = snap.get("monthly_wisdom", null)
	if typeof(mw) == TYPE_DICTIONARY:
		monthly_wisdom = {}
		for k in mw.keys():
			monthly_wisdom[str(k)] = int(mw[k])

	var ma = snap.get("monthly_awards", null)
	if typeof(ma) == TYPE_DICTIONARY:
		monthly_awards = {}
		for k in ma.keys():
			monthly_awards[str(k)] = bool(ma[k])

	cloud_revision = int(snap.get("revision", cloud_revision))
	pending_cloud_sync = false
	save_game()

	# Make the audio match the restored settings.
	if has_node("/root/SoundManager"):
		var sm = get_node("/root/SoundManager")
		if music_on:
			sm.play_background()
		else:
			sm.stop_background()

	if cloud != null:
		cloud.applying_snapshot = false

# Logout / account deleted: stop syncing but KEEP the progress on this device.
func clear_account():
	account_provider = ""
	account_email = ""
	auth_token = ""
	cloud_revision = -1
	pending_cloud_sync = false
	save_game()
	
# ---------------------------------------------------------------
# Leaderboard (local fallback)
# ---------------------------------------------------------------
func build_local_leaderboard(type: String, _scope: String) -> Dictionary:
	var pts = wisdom if type == "all_time" else int(monthly_wisdom.get(current_month_key(), 0))
	var row := {
		"rank": 1,
		"is_me": true,
		"user_id": user_id,
		"nickname": nickname,
		"portrait": portrait,
		"wisdom_points": pts,
		"levels_completed": get_levels_completed(),
		"crown": get_current_crown(),
	}
	return {
		"success": true,
		"leaderboard": [row],
		"my_rank": {"rank": 1, "nickname": nickname, "points": pts},
		"_source": "local",
	}
	
func goto_scene(path: String):
	Transition.go(path)
