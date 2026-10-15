extends Node
# ---------------------------------------------------------------
# RemoteAssets (autoload singleton)
# ---------------------------------------------------------------
# Downloads the images served by the Tile Club API (backgrounds +
# tiles are both just image URLs - see ApiClient.get_backgrounds /
# get_tiles) and caches them:
#   - in memory for the lifetime of this run (instant reuse across
#     screens, e.g. the same background on every screen), and
#   - on disk under user://remote_cache/, so relaunching the app
#     doesn't have to redownload everything it already fetched.
#
# Nothing here ever blocks the UI: every screen already draws a flat
# fallback colour first (see UiKit.add_screen_background), so a slow
# or missing network just means the image pops in a moment later
# instead of the screen looking broken or blank.

var _memory_cache: Dictionary = {}    # url -> Texture2D
var _pending: Dictionary = {}         # url -> Array[Callable] waiting on this url
const CACHE_DIR := "user://remote_cache/"


# Instant, synchronous lookup - returns the texture if it's already in
# memory, or null if it still needs to be fetched (use get_texture()
# for that). Handy when building a UI where you'd rather skip the
# "fallback color, then pop in" flash for images you already have.
func get_cached_texture(url: String) -> Texture2D:
	if url == "":
		return null
	return _memory_cache.get(url, null)


# Fetches `url` (from memory cache, then disk cache, then network, in
# that order) and calls `callback` with the resulting Texture2D, or
# null if it couldn't be loaded. Safe to call the same url many times
# at once (e.g. several tiles on screen sharing one tileset image) -
# only one network request is made and every caller gets notified.
func get_texture(url: String, callback: Callable):
	if url == "":
		callback.call(null)
		return

	if _memory_cache.has(url):
		callback.call(_memory_cache[url])
		return

	if _pending.has(url):
		_pending[url].append(callback)
		return
	_pending[url] = [callback]

	var disk_path = _disk_path_for(url)
	if FileAccess.file_exists(disk_path):
		var tex = _texture_from_bytes(_read_file(disk_path), url)
		if tex:
			_memory_cache[url] = tex
			_resolve_pending(url, tex)
			return
		# Corrupt/unreadable cache file - fall through and redownload.

	_download(url)


func _download(url: String):
	var req = HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(result, code, _headers, body):
		req.queue_free()
		var tex: Texture2D = null
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300 and body.size() > 0:
			tex = _texture_from_bytes(body, url)
			if tex:
				_save_to_disk(url, body)
		if tex:
			_memory_cache[url] = tex
		_resolve_pending(url, tex)
	)
	var err = req.request(url)
	if err != OK:
		req.queue_free()
		_resolve_pending(url, null)


func _resolve_pending(url: String, tex: Texture2D):
	var callbacks: Array = _pending.get(url, [])
	_pending.erase(url)
	for cb in callbacks:
		if cb.is_valid():
			cb.call(tex)


func _texture_from_bytes(body: PackedByteArray, url: String) -> Texture2D:
	if body.is_empty():
		return null
	var img = Image.new()
	var lower = url.to_lower()
	var err: int
	if lower.ends_with(".jpg") or lower.ends_with(".jpeg"):
		err = img.load_jpg_from_buffer(body)
	elif lower.ends_with(".webp"):
		err = img.load_webp_from_buffer(body)
	else:
		# Every background/tile URL from the API is a .png; default to
		# that and fall back to sniffing jpg if it doesn't parse.
		err = img.load_png_from_buffer(body)
		if err != OK:
			err = img.load_jpg_from_buffer(body)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)


func _disk_path_for(url: String) -> String:
	return CACHE_DIR + url.md5_text() + ".bin"


func _read_file(path: String) -> PackedByteArray:
	var f = FileAccess.open(path, FileAccess.READ)
	if not f:
		return PackedByteArray()
	var body = f.get_buffer(f.get_length())
	f.close()
	return body


func _save_to_disk(url: String, body: PackedByteArray):
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var f = FileAccess.open(_disk_path_for(url), FileAccess.WRITE)
	if f:
		f.store_buffer(body)
		f.close()
