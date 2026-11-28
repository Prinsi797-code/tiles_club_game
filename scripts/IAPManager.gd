extends Node

signal products_loaded(prices: Dictionary)     # product_id -> localized price string
signal purchase_started(product_id: String)
signal purchase_succeeded(product_id: String)
signal purchase_failed(product_id: String, message: String)
signal restore_finished(restored_ids: Array)

# product_id -> Remote Config key (coins)
const COIN_PACKS := {
	"coins_1_pack": "coin_1",
	"coins_2_pack": "coin_2",
	"coins_3_pack": "coin_3",
	"coins_4_pack": "coin_4",
	"coins_5_pack": "coin_5",
	"coins_6_pack": "coin_6",
}

# product_id -> Remote Config key prefix
#   <prefix>_coin / <prefix>_back (undo) / <prefix>_magic (hint) / <prefix>_shuffle
const BUNDLES := {
	"super_bundle_pack": "super_bundle",
	"mega_bundle_pack": "mega_bundle",
	"brilliance_bundle_pack": "brilliance_bundle",
	"ultimate_bundle_pack": "ultimate_bundle",
}

const REMOVE_ADS_ID := "remove_ads_package"
const REMOVE_ADS_COIN_KEY := "remove_Ads_coin"   # Remote Config key (capital A, console jaisa)
const REMOVE_ADS_SALE_ID := "remove_ads_sale_package"
const REMOVE_ADS_SALE_COINS := 400               # console me iska key nahi hai, isliye constant
const NON_CONSUMABLE := ["remove_ads_package", "remove_ads_sale_package"]

const FALLBACK_PRICES := {
	"super_bundle_pack": "₹599",
	"mega_bundle_pack": "₹1,199",
	"brilliance_bundle_pack": "₹2,499",
	"ultimate_bundle_pack": "₹3,999",
	"remove_ads_package": "₹599",
	"coins_1_pack": "₹99",
	"coins_2_pack": "₹299",
	"coins_3_pack": "₹499",
	"coins_4_pack": "₹999",
	"coins_5_pack": "₹1,999",
	"coins_6_pack": "₹3,999",
	"remove_ads_sale_package": "₹399",
}

# Internal ID (iOS wali) -> Android Play Console ID
const ANDROID_IDS := {
	"super_bundle_pack": "super",
	"mega_bundle_pack": "mega",
	"brilliance_bundle_pack": "brilliance",
	"ultimate_bundle_pack": "ultimate",
	"remove_ads_package": "remove_ads",
	"remove_ads_sale_package": "remove_ads_sale",
	"coins_1_pack": "coins1",
	"coins_2_pack": "coins2",
	"coins_3_pack": "coins3",
	"coins_4_pack": "coins4",
	"coins_5_pack": "coins5",
	"coins_6_pack": "coins6",
}
var _android_to_internal: Dictionary = {}
var ALL_PRODUCT_IDS: Array = []
var product_prices: Dictionary = {}   # product_id -> localized price string
var _products: Dictionary = {}        # iOS: product_id -> StoreProduct
var _pending: Dictionary = {}         # product_id -> true while a purchase is in flight
var _store_kit = null                 # iOS: StoreKitManager, or null
var _delivered_ids: Array = []        # transaction_ids / purchase tokens already rewarded

# ---- Android (Google Play Billing) ----
var _play = null                      # BillingClient, or null if not Android / plugin missing
var _play_ready := false
var _play_details: Dictionary = {}    # product_id -> product details dict
var _play_current := ""               # product_id of the purchase the user just started
var _restore_requested := false       # true only when the user pressed Restore
var _ios_current := ""                # iOS: jo purchase user ne abhi start kiya

var _restoring_ios := false
var _restore_ids: Array = []

const DELIVERED_PATH := "user://iap_delivered.json"


func _ready():
	_load_delivered()
	for iid in ANDROID_IDS.keys():
		_android_to_internal[ANDROID_IDS[iid]] = iid
		
	ALL_PRODUCT_IDS = COIN_PACKS.keys() + BUNDLES.keys() + [REMOVE_ADS_ID, REMOVE_ADS_SALE_ID]

	if ClassDB.class_exists("StoreKitManager"):
		# ---------- iOS ----------
		_store_kit = ClassDB.instantiate("StoreKitManager")
		_store_kit.transaction_updated.connect(_on_transaction_updated)
		_store_kit.unverified_transaction_updated.connect(_on_unverified_transaction_updated)
		_store_kit.products_request_completed.connect(_on_products_request_completed)
		_store_kit.purchase_completed.connect(_on_purchase_completed)
		_store_kit.restore_completed.connect(_on_restore_completed)
		_store_kit.start()
		request_product_info()
	elif OS.get_name() == "Android" and Engine.has_singleton("GodotGooglePlayBilling"):
		# ---------- Android ----------
		_play = BillingClient.new()
		_play.connected.connect(_on_play_connected)
		_play.disconnected.connect(_on_play_disconnected)
		_play.connect_error.connect(_on_play_connect_error)
		_play.query_product_details_response.connect(_on_play_details)
		_play.query_purchases_response.connect(_on_play_purchases)
		_play.on_purchase_updated.connect(_on_play_purchase_updated)
		_play.consume_purchase_response.connect(func(r): print("[IAP] consume ", r))
		_play.acknowledge_purchase_response.connect(func(r): print("[IAP] ack ", r))
		_play.start_connection()
	else:
		_store_kit = null


# ---------------------------------------------------------------
# Remote Config backed reward data
# ---------------------------------------------------------------

func get_coin_amount(product_id: String) -> int:
	if not COIN_PACKS.has(product_id):
		return 0
	return RemoteConfig.get_int(COIN_PACKS[product_id])

func get_bundle(product_id: String) -> Dictionary:
	if not BUNDLES.has(product_id):
		return {}
	var p: String = BUNDLES[product_id]
	return {
		"coins": RemoteConfig.get_int(p + "_coin"),
		"undo": RemoteConfig.get_int(p + "_back"),
		"hint": RemoteConfig.get_int(p + "_magic"),
		"shuffle": RemoteConfig.get_int(p + "_shuffle"),
	}

func get_remove_ads_bonus() -> int:
	return RemoteConfig.get_int(REMOVE_ADS_COIN_KEY)

# Shop screen isse check karti hai ki config badla ya nahi.
func shop_signature() -> String:
	var parts: Array = [get_remove_ads_bonus()]
	for pid in COIN_PACKS.keys():
		parts.append(get_coin_amount(pid))
	for pid in BUNDLES.keys():
		parts.append(get_bundle(pid))
	return str(parts)


# ---------------------------------------------------------------
# Store (common API used by ShopScreen)
# ---------------------------------------------------------------

func request_product_info():
	if _store_kit != null:
		_store_kit.request_products(PackedStringArray(ALL_PRODUCT_IDS))
	elif _play != null and _play_ready:
		var store_ids := PackedStringArray()
		for pid in ALL_PRODUCT_IDS:
			store_ids.append(_store_id(pid))
		_play.query_product_details(store_ids, BillingClient.ProductType.INAPP)

func purchase(product_id: String):
	if _pending.has(product_id):
		return
	_pending[product_id] = true
	purchase_started.emit(product_id)

	# ---------- Android ----------
	if _play != null:
		if not _play_ready:
			_play.start_connection()   # dobara try
			_fail_now(product_id, "Store not ready. Try again.")
			return
		if not _play_details.has(product_id):
			request_product_info()
			_fail_now(product_id, "Product not available. Try again.")
			return
		_play_current = product_id
		var r = _play.purchase(_store_id(product_id))
		if r.response_code != BillingClient.BillingResponseCode.OK:
			_play_current = ""
			_fail_now(product_id, "Purchase failed.")
		return

	# ---------- iOS ----------
	if _store_kit != null:
		if not _products.has(product_id):
			request_product_info()
			_fail_now(product_id, "Product not available. Try again.")
			return
		_ios_current = product_id
		_store_kit.purchase(_products[product_id])
		return

	# ---------- Editor only: fake purchase (release me kabhi free reward nahi) ----------
	if OS.has_feature("editor"):
		await get_tree().create_timer(0.4).timeout
		_deliver(product_id, "editor_" + str(Time.get_ticks_usec()))
		_pending.erase(product_id)
		purchase_succeeded.emit(product_id)
	else:
		_fail_now(product_id, "Store not available.")


func _fail_now(product_id: String, message: String) -> void:
	_pending.erase(product_id)
	purchase_failed.emit(product_id, message)


func restore_purchases():
	if _play != null:
		if _play_ready:
			_restore_requested = true
			_play.query_purchases(BillingClient.ProductType.INAPP)   # result _on_play_purchases me
		else:
			_play.start_connection()
			restore_finished.emit([])
	elif _store_kit != null:
		_restore_ids.clear()
		_restoring_ios = true
		_store_kit.restore_purchases()
	else:
		restore_finished.emit([])


func is_pending(product_id: String) -> bool:
	return _pending.has(product_id)
	
func _store_id(internal: String) -> String:
	if _play != null:
		return ANDROID_IDS.get(internal, internal)
	return internal

func _internal_id(store: String) -> String:
	if _play != null:
		return _android_to_internal.get(store, store)
	return store

func get_price_text(product_id: String) -> String:
	return product_prices.get(product_id, FALLBACK_PRICES.get(product_id, "--"))


# ---------------------------------------------------------------
# Reward delivery (iOS + Android dono yahi use karte hain)
# ---------------------------------------------------------------

# id = StoreKit transaction_id ya Google purchase_token.
# Remove-ads ka coin bonus sirf tab milta hai jab user ne abhi khud kharida ho
# (_pending me ho) aur ads pehle se removed na ho. Restore/reinstall par bonus nahi.
func _deliver(pid: String, id: String) -> void:
	if _delivered_ids.has(id):
		return
	var is_ads := (pid == REMOVE_ADS_ID or pid == REMOVE_ADS_SALE_ID)
	var bonus := true
	if is_ads:
		bonus = _pending.has(pid) and not GameData.ads_removed
	_grant_reward(pid, bonus)
	_delivered_ids.append(id)
	_save_delivered()


func _grant_reward(product_id: String, give_bonus: bool = true):
	if COIN_PACKS.has(product_id):
		GameData.coins += get_coin_amount(product_id)
	elif BUNDLES.has(product_id):
		var b: Dictionary = get_bundle(product_id)
		GameData.coins += int(b.get("coins", 0))
		GameData.hint_count += int(b.get("hint", 0))
		GameData.undo_count += int(b.get("undo", 0))
		GameData.shuffle_count += int(b.get("shuffle", 0))
	elif product_id == REMOVE_ADS_ID:
		GameData.ads_removed = true
		if give_bonus:
			GameData.coins += get_remove_ads_bonus()
	elif product_id == REMOVE_ADS_SALE_ID:
		GameData.ads_removed = true
		if give_bonus:
			GameData.coins += REMOVE_ADS_SALE_COINS
	GameData.save_game()


# ---------------------------------------------------------------
# iOS handlers (StoreKit 2)
# ---------------------------------------------------------------

func _on_products_request_completed(products: Array, _status: int):
	for p in products:
		if p == null:
			continue
		var pid = p.product_id
		_products[pid] = p
		product_prices[pid] = p.display_price
	products_loaded.emit(product_prices)

func _on_purchase_completed(transaction, status: int, error_message: String):
	print("[IAP] purchase_completed status=", status, " err=", error_message, " tx=", transaction)
	if status == 0:
		_ios_current = ""
		if transaction != null:
			_process_transaction(transaction)
		return

	# Cancel/fail par transaction null aa sakta hai -> jo purchase start kiya tha wahi lo
	var pid: String = transaction.product_id if transaction else ""
	if pid == "":
		pid = _ios_current
	_ios_current = ""
	if pid == "":
		_pending.clear()    # product pata nahi: sab pending saaf, taaki button atke nahi
	else:
		_pending.erase(pid)

	var msg := error_message
	if msg == "":
		msg = "Purchase cancelled." if (status == 2 or status == 4) else "Purchase failed."
	if status == 5:
		msg = "Purchase is pending approval."
	purchase_failed.emit(pid, msg)
	
func _on_transaction_updated(transaction):
	_process_transaction(transaction)

func _process_transaction(transaction) -> void:
	var pid: String = transaction.product_id
	var tid: String = str(transaction.transaction_id)

	if _restoring_ios and not _restore_ids.has(pid):
		_restore_ids.append(pid)

	if transaction.revocation_date > 0.0:
		transaction.finish()
		_pending.erase(pid)
		return

	_deliver(pid, tid)

	transaction.finish()
	_pending.erase(pid)
	purchase_succeeded.emit(pid)

func _on_unverified_transaction_updated(transaction, _verification_error: int):
	var pid: String = transaction.product_id if transaction else ""
	if pid == "":
		pid = _ios_current
	_ios_current = ""
	if pid == "":
		_pending.clear()
	else:
		_pending.erase(pid)
	purchase_failed.emit(pid, "Could not verify this purchase.")
	
func _on_restore_completed(_status: int, _error_message: String):
	_restoring_ios = false
	restore_finished.emit(_restore_ids.duplicate())


# ---------------------------------------------------------------
# Android handlers (Google Play Billing)
# ---------------------------------------------------------------

func _on_play_connected():
	_play_ready = true
	request_product_info()
	# Adhoori purchases recover karo (app crash / network cut ke baad)
	_play.query_purchases(BillingClient.ProductType.INAPP)


func _on_play_disconnected():
	_play_ready = false
	# Thodi der baad dobara connect
	await get_tree().create_timer(5.0).timeout
	if _play != null and not _play_ready:
		_play.start_connection()


func _on_play_connect_error(code, msg):
	print("[IAP] connect_error ", code, " ", msg)
	_play_ready = false


func _on_play_details(result: Dictionary):
	if result.response_code != BillingClient.BillingResponseCode.OK:
		print("[IAP] product details failed: ", result)
		return
	for d in result.product_details:
		var pid: String = _internal_id(d.product_id)   # <-- badla
		_play_details[pid] = d
		var offer: Dictionary = d.get("one_time_purchase_offer_details", {})
		if offer.has("formatted_price"):
			product_prices[pid] = offer.formatted_price
	products_loaded.emit(product_prices)


# query_purchases ka result: startup recovery + Restore button
func _on_play_purchases(result: Dictionary):
	var ids: Array = []
	if result.response_code == BillingClient.BillingResponseCode.OK:
		for p in result.purchases:
			_process_play_purchase(p)
			for sid in p.product_ids:
				ids.append(_internal_id(sid))   # <-- badla
	if _restore_requested:
		_restore_requested = false
		restore_finished.emit(ids)

# User ne abhi kharida (ya Play ne update bheja)
func _on_play_purchase_updated(result: Dictionary):
	if result.response_code == BillingClient.BillingResponseCode.OK:
		for p in result.purchases:
			var pid: String = _internal_id(p.product_ids[0])
			if p.purchase_state == BillingClient.PurchaseState.PENDING:
				_pending.erase(pid)
				purchase_failed.emit(pid, "Purchase is pending approval.")
			else:
				_process_play_purchase(p)
		_play_current = ""
		return

	# Cancel / fail: Play ye nahi batata kaunsa product tha, isliye jo abhi start kiya tha wahi
	var cancelled: bool = result.response_code == BillingClient.BillingResponseCode.USER_CANCELED
	var already_owned: bool = result.response_code == BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED
	var pid := _play_current
	_play_current = ""
	if pid == "":
		_pending.clear()
		return
	_pending.erase(pid)
	if already_owned:
		# Pichli purchase consume nahi hui thi: recover karo
		_play.query_purchases(BillingClient.ProductType.INAPP)
		purchase_failed.emit(pid, "Purchase failed. Please try again.")
	else:
		purchase_failed.emit(pid, "Purchase cancelled." if cancelled else "Purchase failed.")


func _process_play_purchase(p: Dictionary) -> void:
	if p.purchase_state != BillingClient.PurchaseState.PURCHASED:
		return   # PENDING: abhi reward nahi, baad me aayega
	var pid: String = _internal_id(p.product_ids[0])   # <-- badla
	var token: String = p.purchase_token

	_deliver(pid, token)

	# Reward dene ke baad hi consume / acknowledge
	if NON_CONSUMABLE.has(pid):
		if not p.is_acknowledged:
			_play.acknowledge_purchase(token)   # warna 3 din me Google refund kar deta hai
	else:
		_play.consume_purchase(token)           # warna user dubara kharid nahi payega

	_pending.erase(pid)
	purchase_succeeded.emit(pid)


# ---------------------------------------------------------------
# Delivered-id storage
# ---------------------------------------------------------------

func _load_delivered():
	if not FileAccess.file_exists(DELIVERED_PATH):
		return
	var f := FileAccess.open(DELIVERED_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Array:
		_delivered_ids = parsed

func _save_delivered():
	var f := FileAccess.open(DELIVERED_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_delivered_ids))
