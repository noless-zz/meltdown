class_name SkinLoader
extends RefCounted

## Puts a skin pack in use without holding up the view (#2784, SKN-3, PRF-1,
## PRF-3). `Skins.apply` reads, checks and uploads every picture inside one
## frame; here a thread reads and checks them and makes their mip levels, then
## `step` uploads one picture a frame, and in the frame after the last one the
## pack goes on, every surface at once. Until then the pack in use stays.
##
## The last `start` wins: an earlier pack still being read is told to stop and
## is dropped. One thread runs at a time; a new pack waits for the old thread
## rather than the view. A refused pack leaves the pack in use as it is, and
## `step` gives the reason. Freeing the loader, as quitting does, stops the
## thread and waits for it, at most the time of one picture. Presentation only
## (ARC-3).

const READY: String = "ready"

## The pack asked for and not yet in use or refused, "" for none.
var wanted: String = ""

var _thread: Thread = null
## Posted once to end `_thread`'s reading early.
var _stop: Semaphore = null
## Whether a newer choice has made what `_thread` reads useless.
var _dropped: bool = false
## The folder `_thread` reads.
var _dir: String = ""
## The pack as read, or its refusal; {} until it is there.
var _pack: Dictionary = {}
## The slots whose picture is still to be uploaded.
var _left: Array = []
var _textures: Dictionary = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _thread != null:
		_stop.post()
		_thread.wait_to_finish()


## Begins loading pack `id` from where `SkinRoots` finds it, in place of any
## pack still loading.
func start(id: String) -> void:
	if _thread != null:
		_stop.post()
		_dropped = true
	_forget()
	wanted = id
	_begin()


## Once a frame. Returns {} while a pack loads or none was asked for; in the
## frame the pack goes on, or is refused, {"id", "reason"}, `reason` "" when it
## is in use.
func step() -> Dictionary:
	if _thread != null and not _thread.is_alive():
		_collect()
	if wanted == "" or _pack.is_empty():
		return {}
	if not _pack.has("error") and not _left.is_empty():
		_upload(String(_left.pop_back()))
		return {}
	var done: Dictionary = {"id": wanted, "reason": String(_pack.get("error", ""))}
	if _pack.has("error"):
		push_warning("%s; the skin in use stays" % _pack["error"])
	else:
		_pack.erase(READY)
		Skins.put_on(_pack, _textures)
	_forget()
	return done


## Starts reading `wanted`, unless the thread of a dropped pack still runs.
func _begin() -> void:
	if wanted == Skins.DEFAULT_ID:
		_pack = Skins.check(wanted)  # Read at the start and kept; it has no picture.
		return
	if _thread != null:
		return
	var found: Dictionary = SkinRoots.find(wanted, Skins.ROOT)
	if found.has("error"):
		_pack = found
		return
	_dir = String(found["dir"])
	_stop = Semaphore.new()
	_dropped = false
	_thread = Thread.new()
	# Bound to the script, not to this loader, so a running thread never uses a freed one.
	var work: Callable = SkinLoader._read.bind(_dir, Skins.slot_list().duplicate(true), _stop)
	if _thread.start(work) != OK:
		_thread = null
		_pack = {"error": "skin pack %s refused: no thread to read it" % wanted}


## Takes what the finished thread read. When a newer choice stopped it, that
## one is begun instead.
func _collect() -> void:
	var read: Dictionary = _thread.wait_to_finish()
	_thread = null
	if _dropped:
		if wanted != "" and _pack.is_empty():
			_begin()
		return
	SkinRoots.remember(_dir, String(read.get("error", "")))
	_pack = read
	_left = (read.get(READY, {}) as Dictionary).keys()


func _upload(slot: String) -> void:
	_textures[slot] = ImageTexture.create_from_image(_pack[READY][slot] as Image)


func _forget() -> void:
	wanted = ""
	_pack = {}
	_left = []
	_textures = {}


## On the thread: the checked pack in `dir` with the images to upload under
## `READY`, or its refusal. Touches nothing the main thread holds.
static func _read(dir: String, slots_list: Dictionary, stop: Semaphore) -> Dictionary:
	var pack: Dictionary = SkinPack.load_dir(dir, slots_list, {}, stop)
	if pack.has("error"):
		return pack
	var ready: Dictionary = {}
	for slot: String in pack["images"]:
		if stop.try_wait():
			break  # Nobody looks at a dropped pack.
		ready[slot] = SkinPack.ready_image(pack["images"][slot] as Image)
	pack[READY] = ready
	return pack
