extends RefCounted

## Opening the dev menu lists the skin packs without reading a picture (#2783,
## SKN-3, SKN-4, PRF-1, PRF-3), counted with `SkinPack.pictures_read`. What the
## manifest tells is known at once; a broken picture is found when the pack is
## chosen, and is then remembered for as long as the pack's files stay as they
## were. The menu is driven as `DevMenuWiring` does: `show_on` as it opens, then
## `choose`, `step` until the pack has loaded (#2784) and `follow`. Each test has its own storage and choice file, and
## puts them and `default` back.

const STORAGE: String = "user://skin_menu_list_tests/skins"
const CHOICE_FILE: String = "user://skin_menu_list_tests/choice.json"
const SLOTS: Array[String] = ["mine_wall_rock.albedo", "cockpit.albedo"]

var _entry: DevMenuSkin = null
var _model: DevMenuModel = null


func _setup() -> void:
	_clear(STORAGE.get_base_dir())
	DirAccess.make_dir_recursive_absolute(STORAGE)
	SkinRoots.storage = STORAGE
	Skins.apply(Skins.DEFAULT_ID)
	_entry = DevMenuSkin.new()
	_entry.store = SkinChoice.new(CHOICE_FILE)
	_model = DevMenuModel.new(DevMenuSpec.load_file(), [])


func _restore() -> void:
	Skins.apply(Skins.DEFAULT_ID)
	SkinRoots.storage = SkinRoots.STORAGE_ROOT
	_clear(STORAGE.get_base_dir())


func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_clear(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var out: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	out.store_string(text)
	out.close()


## A pack in storage filling both `SLOTS`, each with its own good picture.
func _pack(id: String) -> void:
	var slots: Dictionary = {}
	for slot: String in SLOTS:
		slots[slot] = {"file": "%s.png" % slot, "source": "flat colour written by test_skin_menu_list.gd (#2783)",
			"generator": "Godot Image.save_png, no image model", "licence": "CC0-1.0"}
	_write(STORAGE.path_join(id).path_join(SkinPack.MANIFEST),
			JSON.stringify({"id": id, "name": "Pushed %s" % id, "slots": slots}))
	for slot: String in SLOTS:
		_picture(id, slot)


func _picture(id: String, slot: String) -> void:
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.7, 0.4))
	image.save_png(STORAGE.path_join(id).path_join("%s.png" % slot))


## Opens the menu's list; pack `id` as listed, or {} when it is not.
func _open(id: String) -> Dictionary:
	_entry.show_on(_model)
	return _listed(id)


func _listed(id: String) -> Dictionary:
	for pack: Dictionary in _model.values.skin.packs:
		if pack["id"] == id:
			return pack
	return {}


func _choose(id: String) -> void:
	_entry.choose(SkinChoice.PREFIX + id)
	SkinLoadWait.until_done(_entry)
	_entry.follow(_model)


## Puts the row on pack `id`; what confirming it gives.
func _confirm(id: String) -> String:
	for index: int in _model.values.skin.packs.size():
		if _model.values.skin.packs[index]["id"] == id:
			_model.values.skin.index = index
	return _model.values.skin.confirmed()


func test_opening_the_menu_reads_no_picture() -> String:
	_setup()
	var ids: Array[String] = ["list_a", "list_b", "list_c"]
	for id: String in ids:
		_pack(id)
	var before: int = SkinPack.pictures_read
	var problem: String = ""
	for opening: int in 2:
		for id: String in ids:
			var pack: Dictionary = _open(id)
			if pack.get("name") != "Pushed %s" % id or pack.get("reason") != "":
				problem = "%s is listed as %s" % [id, pack]
	var read: int = SkinPack.pictures_read - before
	_choose(ids[0])
	var chosen: int = SkinPack.pictures_read - before - read
	_restore()
	if problem != "":
		return problem
	if read != 0:
		return "opening the menu read %d pictures" % read
	return "" if chosen == SLOTS.size() else "choosing a pack of %d pictures counted %d" % [SLOTS.size(), chosen]


func test_a_pack_added_between_two_openings_is_in_the_second_list() -> String:
	_setup()
	_pack("list_first")
	var early: Dictionary = _open("list_late")
	_pack("list_late")
	var late: Dictionary = _open("list_late")
	_restore()
	if not early.is_empty():
		return "list_late was listed before it was there: %s" % early
	return "" if late.get("reason") == "" else "the second list has %s" % late


func test_what_the_manifest_tells_is_listed_at_once() -> String:
	_setup()
	_write(STORAGE.path_join("list_broken").path_join(SkinPack.MANIFEST), "not json")
	_pack("list_gone")
	DirAccess.remove_absolute(STORAGE.path_join("list_gone").path_join("%s.png" % SLOTS[1]))
	var before: int = SkinPack.pictures_read
	var broken: String = str(_open("list_broken").get("reason"))
	var gone: String = str(_listed("list_gone").get("reason"))
	var read: int = SkinPack.pictures_read - before
	var confirmed: String = _confirm("list_broken") + _confirm("list_gone")
	_restore()
	if not broken.contains("invalid JSON") or not gone.contains("is missing"):
		return "the reasons are \"%s\" and \"%s\"" % [broken, gone]
	return "" if confirmed == "" and read == 0 else "confirming gave \"%s\", %d pictures read" % [confirmed, read]


func test_a_broken_picture_is_refused_when_chosen_and_default_stays() -> String:
	_setup()
	_pack("list_torn")
	_write(STORAGE.path_join("list_torn").path_join("%s.png" % SLOTS[1]), "not a picture")
	var listed: String = str(_open("list_torn").get("reason"))
	_choose("list_torn")
	var active: String = Skins.active_id()
	var saved: bool = FileAccess.file_exists(CHOICE_FILE)
	var reason: String = str(_listed("list_torn").get("reason"))
	var confirmed: String = _confirm("list_torn")
	var note: String = _model.values.skin.note_text()
	_restore()
	if listed != "":
		return "the list already says \"%s\", so it read the picture" % listed
	if active != Skins.DEFAULT_ID or saved:
		return "%s is in use, saved %s" % [active, saved]
	if not reason.contains("not a readable PNG") or note != reason:
		return "the open menu's row gives \"%s\", its note \"%s\"" % [reason, note]
	return "" if confirmed == "" else "the refused pack can be confirmed again: %s" % confirmed


func test_a_refusal_is_remembered_until_the_files_change() -> String:
	_setup()
	_pack("list_mended")
	_write(STORAGE.path_join("list_mended").path_join("%s.png" % SLOTS[0]), "not a picture")
	_open("list_mended")
	_choose("list_mended")
	var before: int = SkinPack.pictures_read
	var kept: String = str(_open("list_mended").get("reason"))
	var read: int = SkinPack.pictures_read - before
	_picture("list_mended", SLOTS[0])
	var mended: Dictionary = _open("list_mended").duplicate()
	_choose("list_mended")
	var active: String = Skins.active_id()
	_restore()
	if not kept.contains("not a readable PNG") or read != 0:
		return "the next opening gives \"%s\" and read %d pictures" % [kept, read]
	if mended.get("reason") != "" or mended.get("name") != "Pushed list_mended":
		return "the mended pack is listed as %s" % mended
	return "" if active == "list_mended" else "the mended pack was not taken, %s is in use" % active
