extends RefCounted

## The dev menu's Skin entry (#1726, SKN-4, SKN-3, ARC-3, decision record
## 0014), driven through `DevMenuModel.press` as the controllers would: the
## list is `Skins.available()` with `default` first, a usable pack is put in
## use once it has loaded (#2784) and saved on this device, and a refused pack is listed with its
## reason and cannot be chosen. Each test points `SkinRoots.storage` and the
## choice file at scratch paths, and puts them and `default` back.

const STORAGE: String = "user://dev_menu_skin_tests/skins"
const CHOICE_FILE: String = "user://dev_menu_skin_tests/choice.json"
const SLOT: String = "mine_wall_rock.albedo"
const GOOD: String = "pushed_good"
const BROKEN: String = "pushed_broken"


func _setup() -> void:
	_clear(STORAGE.get_base_dir())
	DirAccess.make_dir_recursive_absolute(STORAGE)
	SkinRoots.storage = STORAGE
	Skins.apply(Skins.DEFAULT_ID)
	_write(STORAGE.path_join(GOOD).path_join(SkinPack.MANIFEST), JSON.stringify({"id": GOOD,
		"name": "Pushed pack", "slots": {SLOT: {"file": "a.png",
		"source": "flat colour written by test_dev_menu_skin.gd (#1726)",
		"generator": "Godot Image.save_png, no image model", "licence": "CC0-1.0"}}}))
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.7, 0.4))
	image.save_png(STORAGE.path_join(GOOD).path_join("a.png"))
	_write(STORAGE.path_join(BROKEN).path_join(SkinPack.MANIFEST), "not json")


func _restore() -> void:
	Skins.apply(Skins.DEFAULT_ID)
	SkinRoots.storage = SkinRoots.STORAGE_ROOT
	_clear(STORAGE.get_base_dir())


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var out: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	out.store_string(text)
	out.close()


func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_clear(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


## The shipped menu opened in the mine, its Skin entry filled by `entry`.
func _model(entry: DevMenuSkin) -> DevMenuModel:
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	entry.show_on(model)
	model.open("")
	return model


## One press of `action`, then its release; returns what the press confirmed.
func _press(model: DevMenuModel, action: String) -> String:
	var result: String = model.press({action: true})
	model.press({})
	return result


## Opens the section holding the Skin row and steps down to it; "" or what went wrong.
func _to_skin_row(model: DevMenuModel) -> String:
	for index: int in model.spec.sections.size():
		if (model.spec.sections[index]["kinds"] as Array).has(DevMenuSpec.KIND_SKIN):
			model.selected = DevMenuRows.section_row(index)
	_press(model, DevMenuModel.CONFIRM)
	for i: int in 12:
		if model.kind() == DevMenuSpec.KIND_SKIN:
			return ""
		_press(model, DevMenuModel.DOWN)
	return "no Skin row in its section, the highlight is on %s" % model.kind()


## Steps right to pack `id`; "" or what went wrong.
func _to_pack(model: DevMenuModel, id: String) -> String:
	for i: int in model.values.skin.packs.size():
		if model.values.skin.current().get("id") == id:
			return ""
		_press(model, DevMenuModel.RIGHT)
	return "the Skin row never showed %s" % id


func _entry() -> DevMenuSkin:
	var entry: DevMenuSkin = DevMenuSkin.new()
	entry.store = SkinChoice.new(CHOICE_FILE)
	return entry


func test_the_list_is_the_available_packs_with_default_first() -> String:
	_setup()
	var model: DevMenuModel = _model(_entry())
	var ids: Array[String] = []
	for pack: Dictionary in model.values.skin.packs:
		ids.append(str(pack["id"]))
	var text: String = model.value_text(DevMenuSpec.KIND_SKIN)
	var problem: String = _to_skin_row(model)
	_restore()
	if problem != "":
		return problem
	# `default`, then by id, with the packs the build ships beside it (#2771).
	var others: Array[String] = [BROKEN, GOOD]
	for id: String in SkinRoots.ids_in(Skins.ROOT):
		if id != Skins.DEFAULT_ID:
			others.append(id)
	others.sort()
	var expected: Array[String] = [Skins.DEFAULT_ID]
	expected.append_array(others)
	if ids != expected:
		return "the Skin row lists %s, expected %s" % [ids, expected]
	if not text.contains(model.spec.skin_in_use_text):
		return "the row opens on \"%s\", not the pack in use" % text
	return ""


func test_choosing_a_pack_puts_it_in_use_and_keeps_it() -> String:
	_setup()
	var wall: ShaderMaterial = LevelLookMaterials.wall_material(LevelLook.FALLBACK, LevelLook.FALLBACK["wall_color"])
	var entry: DevMenuSkin = _entry()
	var model: DevMenuModel = _model(entry)
	var problem: String = _to_skin_row(model)
	if problem == "":
		problem = _to_pack(model, GOOD)
	var result: String = _press(model, DevMenuModel.CONFIRM) if problem == "" else ""
	if problem == "" and not entry.takes(result):
		problem = "confirming gave \"%s\", which the entry does not take" % result
	if problem == "":
		entry.choose(result)
		entry.follow(model)
		if not model.value_text(DevMenuSpec.KIND_SKIN).contains(model.spec.skin_loading_text):
			problem = "the chosen pack is not marked as loading: %s" % model.value_text(DevMenuSpec.KIND_SKIN)
		SkinLoadWait.until_done(entry)
		entry.follow(model)
	if problem == "":
		var drawn: Texture2D = wall.get_shader_parameter("skin_albedo")
		if Skins.active_id() != GOOD or drawn == null or drawn != Skins.texture(SLOT):
			problem = "after %s, %s is in use and the wall draws %s" % [result, Skins.active_id(), drawn]
		elif not model.value_text(DevMenuSpec.KIND_SKIN).contains(model.spec.skin_in_use_text):
			problem = "the chosen pack is not marked in use: %s" % model.value_text(DevMenuSpec.KIND_SKIN)
	if problem == "":
		Skins.apply(Skins.DEFAULT_ID)  # As at a new start, before the saved choice is read.
		var started: DevMenuSkin = DevMenuSkin.new()
		started.store = SkinChoice.new(CHOICE_FILE)
		started.store.start()
		if Skins.active_id() != GOOD:
			problem = "the next start put %s in use, not the saved %s" % [Skins.active_id(), GOOD]
	_restore()
	return problem


func test_a_refused_pack_is_listed_with_its_reason_and_cannot_be_chosen() -> String:
	_setup()
	var entry: DevMenuSkin = _entry()
	var model: DevMenuModel = _model(entry)
	var problem: String = _to_skin_row(model)
	if problem == "":
		problem = _to_pack(model, BROKEN)
	var text: String = model.value_text(DevMenuSpec.KIND_SKIN)
	var reason: String = str(model.values.skin.current().get("reason", ""))
	var result: String = _press(model, DevMenuModel.CONFIRM) if problem == "" else "skipped"
	var saved: bool = FileAccess.file_exists(CHOICE_FILE)
	var active: String = Skins.active_id()
	_restore()
	if problem != "":
		return problem
	if reason == "" or not text.contains(model.spec.skin_refused_text) or not text.contains(reason):
		return "the refused pack shows \"%s\" (reason \"%s\")" % [text, reason]
	if result != "" or saved or active != Skins.DEFAULT_ID:
		return "confirming it gave \"%s\", saved %s, %s in use" % [result, saved, active]
	return ""


func test_the_choice_is_a_view_setting_on_this_device() -> String:
	_setup()
	var entry: DevMenuSkin = _entry()
	entry.choose(SkinChoice.PREFIX + GOOD)
	var waited: String = SkinLoadWait.until_done(entry)
	var saved: String = FileAccess.get_file_as_string(CHOICE_FILE)
	var profile_untouched: bool = not saved.is_empty() and SkinChoice.DEFAULT_PATH != ProfileStore.DEFAULT_PATH
	_write(CHOICE_FILE, "[1]")
	var broken: SkinChoice = SkinChoice.new(CHOICE_FILE)
	var after_broken: String = broken.saved()
	_restore()
	if waited != "" or JSON.parse_string(saved) != {SkinChoice.FIELD: GOOD}:
		return "choosing %s gave \"%s\" and saved %s" % [GOOD, waited, saved]
	if not profile_untouched or not SkinChoice.DEFAULT_PATH.begins_with("user://"):
		return "the choice is not kept in its own file on the device: %s" % SkinChoice.DEFAULT_PATH
	if after_broken != Skins.DEFAULT_ID or broken.warnings.size() != 1:
		return "a broken file gave %s with %d warnings" % [after_broken, broken.warnings.size()]
	for path: String in ["res://dev_menu_skin.gd", "res://xr/skin_choice.gd", "res://xr/dev_menu_value_skin.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		for name: String in ["ProfileStore", "LocalSession", "Profile."]:
			if text.contains(name):
				return "%s reaches %s" % [path, name]
	return ""


func test_the_wiring_serves_the_skin_row() -> String:
	var wiring: DevMenuWiring = DevMenuWiring.new()
	var entry: DevMenuEntry = wiring.entry_for(DevMenuSpec.KIND_SKIN)
	if not entry is DevMenuSkin or entry.closes:
		return "the Skin row is served by %s, closing the menu %s" % [entry, entry.closes if entry != null else false]
	return ""


func test_the_menu_suite_switches_to_a_fixture_pack_and_back() -> String:
	var check: GDScript = load("res://acceptance/checks/menu_skin_check.gd")
	var name: String = check.get("CHECK")
	if not AcceptanceCheckFiles.judges().has(name):
		return "no check file judges %s: %s" % [name, AcceptanceCheckFiles.problem()]
	for suite: AcceptanceSuite in AcceptanceSuite.load_named("m6"):
		for step: AcceptanceStep in suite.steps:
			if step.id == name:
				var in_part: bool = FileAccess.get_file_as_string("res://acceptance/suites/m6/menu.json").contains("\"%s\"" % name)
				return "" if step.has_check(name) and step.has_check("no_script_errors") and in_part \
					else "the %s step checks %s" % [name, step.checks]
	return "m6 has no %s step" % name
