extends RefCounted

## The `menu_labels` check (#1852, PLT-5, CMF-4, ARC-3, DEV-6, decision record
## 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/menu.json`:
##
##     {"id": "menu_labels", "replay": "res://acceptance/replays/basic_flight.replay",
##      "checks": ["no_script_errors", "menu_labels"]}
##
## After the flight, scripted controller values go through the scene's own
## `apply_controls` and `advance_frame`: a tap opens the menu in the mine, the
## stick steps down to the section holding the Controller labels row and A
## opens it, the stick steps down to the row, right to Hidden and A chooses
## it. Both hands' labels must then be hidden and the hint under the left
## controller shown. Then the row steps to Always shown and A chooses it: the
## labels must be back at full opacity and the hint gone. A tap closes the
## menu. The setting is a fresh in-memory one for the check, and the rig's own
## is put back after, so nothing is saved. The hold on the stick click, the
## other way back, is covered by the unit tests: its hold time follows the
## steady clock, which scripted frames do not advance.

const CHECK: String = "menu_labels"
const MenuSkin := preload("res://acceptance/checks/menu_skin_check.gd")
const RIG_PATH: NodePath = ^"XRRig"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring if main != null else null
	var rig: Node = main.get_node_or_null(RIG_PATH) if main != null else null
	var visibility: LabelVisibility = rig.get("labels") as LabelVisibility if rig != null else null
	if menu == null or visibility == null or menu.entry_for(DevMenuSpec.KIND_LABELS) == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no Controller labels row or no rig labels"]
	var kept: LabelSetting = visibility.setting
	visibility.setting = LabelSetting.new()
	var verdict: Array = judge_row(main, menu, rig, measurements)
	if menu.is_open():
		menu.menu.close()
	visibility.setting = kept
	rig.call("apply_labels")
	return verdict


## Opens the menu, chooses Hidden and then Always shown on the row.
static func judge_row(main: Node, menu: DevMenuWiring, rig: Node, measurements: Dictionary) -> Array:
	MenuSkin._frame(main, {})
	MenuSkin._tap(main)
	if not menu.is_open():
		return [AcceptanceReport.RESULT_FAIL, "a tap after the flight did not open the menu"]
	var model: DevMenuModel = menu.menu.model
	var section: int = -1
	for index: int in model.spec.sections.size():
		if (model.spec.sections[index]["kinds"] as Array).has(DevMenuSpec.KIND_LABELS):
			section = index
	if section == -1:
		return [AcceptanceReport.RESULT_FAIL, "no section of dev_menu.json holds the Controller labels row"]
	var down: Dictionary = {"right_stick": Vector2(0.0, -1.0)}
	if not MenuSkin._press_until(main, down, func() -> bool: return model.selected == DevMenuRows.section_row(section)):
		return [AcceptanceReport.RESULT_FAIL, "the stick never reached the section"]
	MenuSkin._press(main, {"buttons": {MenuSkin.A: true}})
	if not MenuSkin._press_until(main, down, func() -> bool: return model.kind() == DevMenuSpec.KIND_LABELS):
		return [AcceptanceReport.RESULT_FAIL, "the stick never reached the Controller labels row"]
	var seen: PackedStringArray = PackedStringArray()
	for mode: String in [LabelSetting.HIDDEN, LabelSetting.SHOWN]:
		if not MenuSkin._press_until(main, {"right_stick": Vector2(1.0, 0.0)},
				func() -> bool: return model.values.labels.current() == mode):
			return [AcceptanceReport.RESULT_FAIL, "the row never showed %s" % mode]
		MenuSkin._press(main, {"buttons": {MenuSkin.A: true}})
		var problem: String = _labels_problem(rig, mode)
		seen.append("%s: %s" % [mode, model.value_text(DevMenuSpec.KIND_LABELS)])
		if problem != "":
			return [AcceptanceReport.RESULT_FAIL, "after choosing %s: %s" % [mode, problem]]
	measurements["menu_labels_rows"] = ", ".join(seen)
	MenuSkin._tap(main)
	if menu.is_open():
		return [AcceptanceReport.RESULT_FAIL, "the closing tap left the menu open"]
	return [AcceptanceReport.RESULT_PASS, "hid the labels and brought them back from the menu (%s)" % ", ".join(seen)]


## "" when `rig`'s labels and hint are as `mode` should leave them.
static func _labels_problem(rig: Node, mode: String) -> String:
	var hint: LabelHint = rig.call("label_hint") as LabelHint
	if hint == null:
		return "the rig has no hint under the left controller"
	var hidden: String = AcceptanceLabelsShown.hidden_problem(rig)
	if mode == LabelSetting.HIDDEN:
		if hidden == "":
			return "the labels are still shown"
		return "" if hint.visible else "the hint is not shown"
	if hidden != "":
		return hidden
	return "the hint is still shown" if hint.visible else ""
