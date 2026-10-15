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

const REMOVE_ADS_ID := "remove_ads_pack"
const REMOVE_ADS_COIN_KEY := "remove_Ads_coin"   # Remote Config key (capital A, console jaisa)
const REMOVE_ADS_SALE_ID := "remove_ads_sale_pack"
const REMOVE_ADS_SALE_COINS := 400               # console me iska key nahi hai, isliye constant

const FALLBACK_PRICES := {
	"super_bundle_pack": "₹599",
	"mega_bundle_pack": "₹1,199",
	"brilliance_bundle_pack": "₹2,499",
	"ultimate_bundle_pack": "₹3,999",
	"remove_ads_pack": "₹599",
	"coins_1_pack": "₹99",
	"coins_2_pack": "₹299",
	"coins_3_pack": "₹499",
	"coins_4_pack": "₹999",
	"coins_5_pack": "₹1,999",
	"coins_6_pack": "₹3,999",
	"remove_ads_sale_pack": "₹399",
}

var ALL_PRODUCT_IDS: Array = []

var product_prices: Dictionary = {}   # product_id -> localized price string
var _products: Dictionary = {}        # product_id -> StoreProduct (needed to actually call purchase())
var _pending: Dictionary = {}         # product_id -> true while a purchase is in flight
var _store_kit = null                 # StoreKitManager instance, or null if the addon isn't installed
var _delivered_ids: Array = []        # transaction_ids already rewarded (StoreKit can re-send until finish())

const DELIVERED_PATH := "user://iap_delivered.json"

func _ready():
	_load_delivered()
	ALL_PRODUCT_IDS = COIN_PACKS.keys() + BUNDLES.keys() + [REMOVE_ADS_ID, REMOVE_ADS_SALE_ID]

	if ClassDB.class_exists("StoreKitManager"):
		_store_kit = ClassDB.instantiate("StoreKitManager")
		_store_kit.transaction_updated.connect(_on_transaction_updated)
		_store_kit.unverified_transaction_updated.connect(_on_unverified_transaction_updated)
		_store_kit.products_request_completed.connect(_on_products_request_completed)
		_store_kit.purchase_completed.connect(_on_purchase_completed)
		_store_kit.restore_completed.connect(_on_restore_completed)
		_store_kit.start()
		request_product_info()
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
# Store
# ---------------------------------------------------------------

func request_product_info():
	if _store_kit == null:
		return
	_store_kit.request_products(PackedStringArray(ALL_PRODUCT_IDS))


func purchase(product_id: String):
	if _pending.has(product_id):
		return
	_pending[product_id] = true
	purchase_started.emit(product_id)

	if _store_kit == null or not _products.has(product_id):
		await get_tree().create_timer(0.4).timeout
		_grant_reward(product_id)
		_pending.erase(product_id)
		purchase_succeeded.emit(product_id)
		return

	_store_kit.purchase(_products[product_id])

func restore_purchases():
	if _store_kit == null:
		restore_finished.emit([])
		return
	_store_kit.restore_purchases()

func is_pending(product_id: String) -> bool:
	return _pending.has(product_id)

func get_price_text(product_id: String) -> String:
	return product_prices.get(product_id, FALLBACK_PRICES.get(product_id, "--"))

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
		# Success: StoreKit 2 in-app purchase ka result yahin aata hai
		if transaction != null:
			_process_transaction(transaction)
		return
	var pid = transaction.product_id if transaction else ""
	_pending.erase(pid)
	var msg := error_message
	if msg == "":
		msg = "Purchase cancelled." if (status == 2 or status == 4) else "Purchase failed."
	if status == 5:
		msg = "Purchase is pending approval."
	purchase_failed.emit(pid, msg)


func _on_transaction_updated(transaction):
	_process_transaction(transaction)


# Dono signals ke liye ek hi jagah. _delivered_ids se dobara reward nahi milta.
func _process_transaction(transaction) -> void:
	var pid: String = transaction.product_id
	var tid: String = str(transaction.transaction_id)

	if transaction.revocation_date > 0.0:
		transaction.finish()
		_pending.erase(pid)
		return

	if not _delivered_ids.has(tid):
		_grant_reward(pid)
		_delivered_ids.append(tid)
		_save_delivered()

	transaction.finish()
	_pending.erase(pid)
	purchase_succeeded.emit(pid)
	
func _on_unverified_transaction_updated(transaction, _verification_error: int):
	var pid = transaction.product_id if transaction else ""
	_pending.erase(pid)
	purchase_failed.emit(pid, "Could not verify this purchase.")

func _on_restore_completed(_status: int, _error_message: String):
	restore_finished.emit([])


func _grant_reward(product_id: String):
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
		GameData.coins += get_remove_ads_bonus()
	elif product_id == REMOVE_ADS_SALE_ID:
		GameData.ads_removed = true
		GameData.coins += REMOVE_ADS_SALE_COINS
	GameData.save_game()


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
