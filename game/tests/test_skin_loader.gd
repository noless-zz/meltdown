extends RefCounted

## A chosen skin pack loads away from the main thread (#2784, SKN-3, SKN-4,
## PRF-1, PRF-3, ARC-3): the old look stays on every surface until the new one
## goes on all of them in one frame, the last choice wins, a refused pack
## changes nothing, and no thread outlives its loader. Uses the build's own
## packs, as their full set of pictures takes long enough to read for a second
## choice or a quit to fall inside it.

const STORAGE: String = "user://skin_loader_tests/skins"
const CHOICE_FILE: String = "user://skin_loader_tests/choice.json"
const OLD: String = "retro"
const NEW: String = "winter_holiday"
const TORN: String = "loader_torn"
const TARGETS: Array[String] = [Skins.WALL_TARGET, Skins.COCKPIT_TARGET, Skins.BASE_WALLS_TARGET, Skins.ROBOTS_TARGET]

var _entry: DevMenuSkin = null
var _materials: Array[ShaderMaterial] = []


func _setup() -> void:
	_clear()
	DirAccess.make_dir_recursive_absolute(STORAGE.path_join(TORN))
	SkinRoots.storage = STORAGE
	var slot: Dictionary = {"file": "a.png", "source": "no picture, written by test_skin_loader.gd (#2784)",
		"generator": "none", "licence": "CC0-1.0"}
	_write(STORAGE.path_join(TORN).path_join(SkinPack.MANIFEST),
			JSON.stringify({"id": TORN, "name": "Torn", "slots": {"cockpit.albedo": slot}}))
	_write(STORAGE.path_join(TORN).path_join("a.png"), "not a picture")
	Skins.apply(OLD)
	_entry = DevMenuSkin.new()
	_entry.store = SkinChoice.new(CHOICE_FILE)
	_materials = []
	for target: String in TARGETS:
		var material: ShaderMaterial = ShaderMaterial.new()
		Skins.dress_pictures(material, target, "skin", ["albedo"] as Array[String])
		_materials.append(material)


func _restore() -> void:
	_entry = null
	_materials = []
	Skins.apply(Skins.DEFAULT_ID)
	SkinRoots.storage = SkinRoots.STORAGE_ROOT
	_clear()


func _clear() -> void:
	for path: String in [STORAGE.path_join(TORN).path_join(SkinPack.MANIFEST), STORAGE.path_join(TORN).path_join("a.png"),
			STORAGE.path_join(TORN), STORAGE, CHOICE_FILE, STORAGE.get_base_dir()]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)


func _write(path: String, text: String) -> void:
	var out: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	out.store_string(text)
	out.close()


func _choose(id: String) -> void:
	_entry.choose(SkinChoice.PREFIX + id)


## The albedo each of `_materials` wears now.
func _worn() -> Array[Texture2D]:
	var worn: Array[Texture2D] = []
	for material: ShaderMaterial in _materials:
		worn.append(material.get_shader_parameter("skin_albedo") as Texture2D)
	return worn


func _saved() -> String:
	return FileAccess.get_file_as_string(CHOICE_FILE) if FileAccess.file_exists(CHOICE_FILE) else ""


func test_the_old_pack_dresses_all_until_the_new_one_does_in_one_frame() -> String:
	_setup()
	var old: Array[Texture2D] = _worn()
	var slots: int = SkinPack.read_manifest(Skins.ROOT.path_join(NEW), Skins.slot_list())["files"].size()
	var seen: Dictionary = {"left": [] as Array[int], "problem": ""}
	var loader: SkinLoader = _entry.store._loader
	_choose(NEW)
	var waited: String = SkinLoadWait.until_done(_entry, func() -> void:
		var worn: Array[Texture2D] = _worn()
		if Skins.active_id() == OLD:
			if not loader._pack.is_empty():
				seen["left"].append(loader._left.size())
			if worn != old:
				seen["problem"] = "a surface changed before the pack was on"
		else:
			for at: int in worn.size():
				if worn[at] == null or worn[at] == old[at] or worn[at] != Skins.texture("%s.albedo" % TARGETS[at]):
					seen["problem"] = "%s was not redressed with the others" % TARGETS[at])
	var active: String = Skins.active_id()
	var saved: String = _saved()
	_restore()
	if old.has(null):
		return "%s leaves a surface without a picture, so nothing is compared" % OLD
	if waited != "" or seen["problem"] != "":
		return "%s%s" % [waited, seen["problem"]]
	if active != NEW or JSON.parse_string(saved) != {SkinChoice.FIELD: NEW}:
		return "%s is in use, saved %s" % [active, saved]
	# One upload a frame, then the pack goes on in a frame of its own.
	var expected: Array = range(slots - 1, -1, -1)
	return "" if seen["left"] == expected else "pictures left after each frame: %s, expected %s" % [seen["left"], expected]


func test_no_picture_is_read_on_the_main_thread_once_the_game_runs() -> String:
	_setup()
	var all: int = SkinPack.pictures_read
	var on_main: int = SkinPack.pictures_read_on_main
	_choose(NEW)
	var waited: String = SkinLoadWait.until_done(_entry)
	_choose(TORN)
	waited += SkinLoadWait.until_done(_entry)
	_choose(Skins.DEFAULT_ID)
	waited += SkinLoadWait.until_done(_entry)
	all = SkinPack.pictures_read - all
	on_main = SkinPack.pictures_read_on_main - on_main
	var active: String = Skins.active_id()
	_restore()
	if waited != "" or active != Skins.DEFAULT_ID:
		return "%s%s is in use" % [waited, active]
	return "" if all > 1 and on_main == 0 else "%d pictures read, %d of them on the main thread" % [all, on_main]


func test_a_loaded_picture_is_the_one_apply_would_make() -> String:
	_setup()
	_choose(NEW)
	SkinLoadWait.until_done(_entry)
	var loaded: Dictionary = {}
	for target: String in TARGETS:
		loaded[target] = Skins.texture("%s.albedo" % target).get_image()
	Skins.apply(NEW)
	var problem: String = ""
	for target: String in TARGETS:
		var applied: Image = Skins.texture("%s.albedo" % target).get_image()
		var got: Image = loaded[target]
		if not got.has_mipmaps() or got.get_format() != applied.get_format() or got.get_data() != applied.get_data():
			problem = "%s differs from what apply makes" % target
	_restore()
	return problem


func test_two_quick_choices_end_on_the_last() -> String:
	var problem: String = ""
	for last: String in [NEW, Skins.DEFAULT_ID, "future"]:
		_setup()
		_choose("future")
		_entry.step()
		_choose("high_vis")
		_choose(last)
		var seen: Array[String] = []
		var waited: String = SkinLoadWait.until_done(_entry, func() -> void:
			if not seen.has(Skins.active_id()):
				seen.append(Skins.active_id()))
		# A dropped thread that still runs must not bring its pack on afterwards.
		for i: int in 200:
			_entry.step()
			OS.delay_msec(1)
		var active: String = Skins.active_id()
		var saved: String = _saved()
		_restore()
		seen.erase(OLD)
		if waited != "" or active != last or seen != [last] or JSON.parse_string(saved) != {SkinChoice.FIELD: last}:
			problem = "choosing %s last: %s in use, %s seen, saved %s %s" % [last, active, seen, saved, waited]
	return problem


func test_a_refused_pack_leaves_the_look_and_gives_its_reason() -> String:
	_setup()
	var old: Array[Texture2D] = _worn()
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	_entry.show_on(model)
	_choose(TORN)
	var waited: String = SkinLoadWait.until_done(_entry)
	_entry.follow(model)
	var reason: String = ""
	for pack: Dictionary in model.values.skin.packs:
		if pack["id"] == TORN:
			reason = pack["reason"]
	var kept: bool = _worn() == old and Skins.active_id() == OLD
	var saved: String = _saved()
	_choose("loader_nowhere")
	waited += SkinLoadWait.until_done(_entry)
	kept = kept and Skins.active_id() == OLD and _saved() == ""
	_restore()
	if waited != "" or not kept or saved != "":
		return "%s the look was kept: %s, saved \"%s\"" % [waited, kept, saved]
	return "" if reason.contains("not a readable PNG") else "the row's reason is \"%s\"" % reason


func test_opening_the_menu_again_while_a_pack_loads_says_so() -> String:
	_setup()
	_choose(NEW)
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	_entry.show_on(model)
	var notes: Dictionary = {}
	for at: int in model.values.skin.packs.size():
		model.values.skin.index = at
		notes[model.values.skin.packs[at]["id"]] = model.values.skin.note_text()
	_restore()
	if notes.get(NEW) != model.spec.skin_loading_text or notes.get(OLD) != model.spec.skin_in_use_text:
		return "the rows' notes are %s" % notes
	return ""


func test_the_wiring_loads_on_with_the_menu_closed() -> String:
	_setup()
	var wiring: DevMenuWiring = DevMenuWiring.new()
	var entry: DevMenuSkin = wiring.entry_for(DevMenuSpec.KIND_SKIN) as DevMenuSkin
	entry.store = SkinChoice.new(CHOICE_FILE)
	Skins.apply(OLD)
	entry.choose(SkinChoice.PREFIX + NEW)
	for i: int in SkinLoadWait.MAX_FRAMES:
		if entry.store.loading() == "":
			break
		wiring.read(ControllerSampler.idle_values())
		OS.delay_msec(1)
	var active: String = Skins.active_id()
	_restore()
	return "" if active == NEW else "with the menu closed %s stays in use" % active


func test_quitting_while_a_pack_loads_leaves_no_thread() -> String:
	_setup()
	_choose(NEW)
	var loader: WeakRef = weakref(_entry.store._loader)
	var thread: Thread = (loader.get_ref() as SkinLoader)._thread
	var ran: bool = thread != null and thread.is_started()
	_entry = null
	var left: bool = thread != null and (thread.is_started() or thread.is_alive())
	var freed: bool = loader.get_ref() == null
	var active: String = Skins.active_id()
	_restore()
	if not ran:
		return "no thread was reading the pack"
	return "" if freed and not left and active == OLD else "loader freed %s, thread left %s, %s in use" % [freed, left, active]
