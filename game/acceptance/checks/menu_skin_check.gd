extends RefCounted

## The `menu_skin` check (#1726, SKN-4, SKN-3, ARC-3, DEV-6, decision record
## 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/menu.json`:
##
##     {"id": "menu_skin", "replay": "res://acceptance/replays/basic_flight.replay",
##      "checks": ["no_script_errors", "menu_skin"]}
##
## After the flight a fixture pack is written into the game's storage, as
## `tools/push_skin.ps1` would leave it (`skin_from_storage_check.gd` writes it).
## Then scripted controller values go through the scene's own `apply_controls`
## and `advance_frame`: a tap opens the menu in the mine, the stick steps down
## to the section holding the Skin row and A opens it, the stick steps down to
## the row and right to the pack, and A chooses it. The pack loads away from the
## main thread (#2784), so frames go by until it is on. It must then be in use,
## its wall texture loaded and the row marked in use; the view is saved as
## `m6/<step id>_pack.png` (skipped headless). The stick then steps back to
## `default`, A chooses it and a tap closes the menu. The choice goes to a
## scratch file, so the developer's own saved skin is left alone, and the
## pack's folder is removed whatever happened.

const CHECK: String = "menu_skin"
const SkinFromStorage := preload("res://acceptance/checks/skin_from_storage_check.gd")
const CHOICE_FILE: String = "user://meltdown_acceptance_menu_skin_choice.json"
const FRAME: float = 1.0 / 72.0
const A: String = "right_button_lower"
## More presses than the menu has rows or packs; a walk that needs more is lost.
const MAX_STEPS: int = 24
## Frames a chosen pack may take to go on, and the real wait before each, as a
## step's frames follow each other faster than a thread reads.
const MAX_LOAD_FRAMES: int = 1000
const LOAD_WAIT_MSEC: int = 5


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring if main != null else null
	var entry: DevMenuSkin = menu.entry_for(DevMenuSpec.KIND_SKIN) as DevMenuSkin if menu != null else null
	if entry == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene's dev menu has no Skin entry"]
	var kept_store: SkinChoice = entry.store
	entry.store = SkinChoice.new(CHOICE_FILE)
	var dir: String = SkinRoots.storage.path_join(SkinFromStorage.PACK_ID)
	var written: String = SkinFromStorage.write_pack(dir)
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, "cannot write the pack: %s" % written]
	if written == "":
		verdict = judge_switch(runner, step.id, menu, measurements)
	if menu.is_open():
		menu.menu.close()
		_frame(main, {})
	Skins.apply(Skins.DEFAULT_ID)
	SkinFromStorage.remove_pack(dir)
	entry.store = kept_store
	if FileAccess.file_exists(CHOICE_FILE):
		DirAccess.remove_absolute(CHOICE_FILE)
	return verdict


## Opens the menu, chooses the fixture pack and then `default` with the controls.
static func judge_switch(runner: AcceptanceRunner, step_id: String, menu: DevMenuWiring,
		measurements: Dictionary) -> Array:
	var main: Node = runner.main
	_frame(main, {})
	_tap(main)
	if not menu.is_open() or menu.menu.model.place != DevMenuPlaces.MINE:
		return [AcceptanceReport.RESULT_FAIL, "a tap after the flight did not open the menu in the mine"]
	var model: DevMenuModel = menu.menu.model
	var section: int = _skin_section(model.spec)
	if section == -1:
		return [AcceptanceReport.RESULT_FAIL, "no section of dev_menu.json holds the Skin row"]
	var down: Dictionary = {"right_stick": Vector2(0.0, -1.0)}
	if not _press_until(main, down, func() -> bool: return model.selected == DevMenuRows.section_row(section)):
		return [AcceptanceReport.RESULT_FAIL, "the stick never reached the %s section" % model.spec.sections[section]["label"]]
	_press(main, {"buttons": {A: true}})
	if not _press_until(main, down, func() -> bool: return model.kind() == DevMenuSpec.KIND_SKIN):
		return [AcceptanceReport.RESULT_FAIL, "the stick never reached the Skin row"]
	var listed: Array[String] = []
	for pack: Dictionary in model.values.skin.packs:
		listed.append(str(pack["id"]))
	measurements["menu_skin_list"] = ",".join(listed)
	var verdict: Array = _choose(main, model, SkinFromStorage.PACK_ID, Vector2(1.0, 0.0))
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	if Skins.texture(SkinFromStorage.SLOT) == null:
		return [AcceptanceReport.RESULT_FAIL, "the pack's %s texture did not load" % SkinFromStorage.SLOT]
	var row: String = model.value_text(DevMenuSpec.KIND_SKIN)
	measurements["menu_skin_row"] = row
	if not row.contains(model.spec.skin_in_use_text):
		return [AcceptanceReport.RESULT_FAIL, "the chosen pack's row reads \"%s\", not in use" % row]
	measurements["screenshot"] = SkinFromStorage._shot(runner, "%s_pack.png" % step_id)
	verdict = _choose(main, model, Skins.DEFAULT_ID, Vector2(-1.0, 0.0))
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	_tap(main)
	if menu.is_open():
		return [AcceptanceReport.RESULT_FAIL, "the closing tap left the menu open"]
	return [AcceptanceReport.RESULT_PASS, "listed %s; chose %s and back to default from the menu; screenshot: %s" % [
		listed, SkinFromStorage.PACK_ID, measurements["screenshot"]]]


## Steps the Skin row by `stick` to pack `id` and confirms it; it must then come into use.
static func _choose(main: Node, model: DevMenuModel, id: String, stick: Vector2) -> Array:
	if not _press_until(main, {"right_stick": stick},
			func() -> bool: return model.values.skin.current().get("id", "") == id):
		return [AcceptanceReport.RESULT_FAIL, "the Skin row never showed %s" % id]
	_press(main, {"buttons": {A: true}})
	for i: int in MAX_LOAD_FRAMES:
		if Skins.active_id() == id:
			break
		OS.delay_msec(LOAD_WAIT_MSEC)
		_frame(main, {})
	_frame(main, {})  # The row's note follows a frame later.
	if Skins.active_id() != id:
		return [AcceptanceReport.RESULT_FAIL, "choosing %s left %s in use" % [id, Skins.active_id()]]
	return [AcceptanceReport.RESULT_PASS, ""]


## The index of the section listing the Skin row, or -1.
static func _skin_section(spec: DevMenuSpec) -> int:
	for index: int in spec.sections.size():
		if (spec.sections[index]["kinds"] as Array).has(DevMenuSpec.KIND_SKIN):
			return index
	return -1


## Presses `values` until `done` holds, at most `MAX_STEPS` times; whether it came to hold.
static func _press_until(main: Node, values: Dictionary, done: Callable) -> bool:
	for i: int in MAX_STEPS:
		if bool(done.call()):
			return true
		_press(main, values)
	return bool(done.call())


## One press and its release.
static func _press(main: Node, values: Dictionary) -> void:
	_frame(main, values)
	_frame(main, {})


## A tap of the menu button: a frame down, a frame up.
static func _tap(main: Node) -> void:
	_press(main, {"buttons": {ControllerSampler.MENU_BUTTON: true}})


static func _frame(main: Node, changes: Dictionary) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	for key: String in changes:
		values[key] = changes[key]
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)
