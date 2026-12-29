extends RefCounted

## The `menu_look` check (#1458, CRW-2, PLT-5, DEV-6, decision record 0005),
## lane-c's file under `acceptance/checks/`. In `suites/m6/menu.json`:
##
##     {"id": "menu_look", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "menu_look"]}
##
## After the flight, scripted controller values go through the scene's own
## `apply_controls` and `advance_frame`: a tap opens the menu in the mine, and
## every row it shows must draw its icon from the base's set (no plain marker)
## and every value row its drawing. A opens the Comfort section, whose rows are
## checked the same way, and a screenshot is saved of each list. In the
## section a scripted aim pose (`AimHand.script_pose`) points at each row in
## turn, from the last up, and the highlight must follow it (#1550). A tap
## closes it. Then the ship is lost and restart pressed, so the hub opens in the room
## (`hub_room_check.gd`), and the same is checked and saved at the base. The
## profile and fitting are kept in scratch files. Whether the menu reads at a
## glance with fewer words stays a headset check.

const CHECK: String = "menu_look"
const MenuAtBase := preload("res://acceptance/checks/menu_at_base_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_menu_look_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_menu_look_fitting.json"
const A: String = "right_button_lower"
const SKIPPED: String = "skipped"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## In steps with drawn frames between, so each picture has its words (#3232).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var menu: DevMenuWiring = runner.main.get("dev_menu") as DevMenuWiring
	frames.on_end(func() -> void:
		if menu != null and menu.is_open():
			menu.menu.close()
			MenuAtBase.frame(runner.main, {}))
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin_lost(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	if base.problem == "" and menu == null:
		base.problem = "the scene has no dev menu"
	var steps: Array[Callable] = _looks(base, step.id, DevMenuPlaces.MINE, "mine")
	steps.append_array([base.lose_run, base.arrive] as Array[Callable])
	steps.append_array(_looks(base, step.id, DevMenuPlaces.BASE, "base"))
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The steps that open the menu at `place`, check and photograph the top list and the first section, and close it.
static func _looks(base: AcceptanceDrawnBase, step_id: String, place: String, where: String) -> Array[Callable]:
	var steps: Array[Callable] = AcceptancePicture.show_and_take(base, CHECK, "%s_%s_top.png" % [step_id, where],
		"screenshot_%s_top" % where, _open.bind(base, place, where))
	steps.append_array(AcceptancePicture.show_and_take(base, CHECK, "%s_%s_section.png" % [step_id, where],
		"screenshot_%s_section" % where, _open_section.bind(base, where)))
	steps.append(_point_and_close.bind(base, where))
	return steps


static func _open(base: AcceptanceDrawnBase, place: String, where: String) -> String:
	var main: Node = base.runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	MenuAtBase.frame(main, {})
	MenuAtBase.tap(main)
	if not menu.is_open() or menu.menu.model.place != place:
		return "a tap did not open the menu in the %s" % where
	return ""


static func _open_section(base: AcceptanceDrawnBase, where: String) -> String:
	var main: Node = base.runner.main
	var menu: DevMenu = (main.get("dev_menu") as DevMenuWiring).menu
	var problem: String = _list_problem(base, menu, where, "top")
	if problem != "":
		return problem
	MenuAtBase.frame(main, {"buttons": {A: true}})  # The first row is the Comfort section.
	MenuAtBase.frame(main, {})
	return "A on the first row in the %s opened no section" % where if menu.model.rows.section == DevMenuRows.TOP else ""


static func _point_and_close(base: AcceptanceDrawnBase, where: String) -> String:
	var main: Node = base.runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var problem: String = _list_problem(base, menu.menu, where, "section")
	if problem != "":
		return problem
	problem = pointing_problem(main, menu.menu)
	base.measured["pointed_%s" % where] = problem if problem != "" \
		else "the highlight followed the aim over %d rows" % menu.menu.shown_rows().size()
	if problem != "" and not problem.begins_with(SKIPPED):
		return "in the %s %s" % [where, problem]
	MenuAtBase.tap(main)
	if menu.is_open():
		return "the second tap left the menu open in the %s" % where
	base.summary = "in the mine and at the base every row drew its icon and value: %s rows" % base.measured["rows_checked"]
	return ""


## Notes the rows of the `list` just photographed; what is wrong with them, or "".
static func _list_problem(base: AcceptanceDrawnBase, menu: DevMenu, where: String, list: String) -> String:
	base.measured["rows_%s_%s" % [where, list]] = " | ".join(menu.texts())
	base.measured["rows_checked"] = int(base.measured.get("rows_checked", 0)) + menu.shown_rows().size()
	var problem: String = rows_problem(menu)
	return "in the %s's %s list %s" % [where, list, problem] if problem != "" else ""


## Why the rows `menu` shows do not each draw an icon and, for a value, its drawing; "" when they do.
static func rows_problem(menu: DevMenu) -> String:
	var rows: Array[int] = menu.model.rows.visible_rows()
	var drawn: Array[DevMenuRow] = menu.shown_rows()
	if drawn.size() != rows.size() or rows.is_empty():
		return "%d rows drew for %d shown" % [drawn.size(), rows.size()]
	for i: int in rows.size():
		var text: String = DevMenu.row_text(menu.model, rows[i], false)
		if drawn[i].icon == null or drawn[i].icon.part_count() == 0:
			return "\"%s\" has no icon" % text
		var has_value: bool = rows[i] >= 0 and menu.model.value(str(menu.model.spec.entries[rows[i]]["kind"])) != null
		if has_value and drawn[i].drawing.part_count() == 0:
			return "\"%s\" does not draw its value" % text
	if not menu.icons.fell_back.is_empty():
		return "fell back to the plain marker for %s" % [menu.icons.fell_back]
	return ""


## Why the highlight does not follow a scripted aim over the rows `menu`
## shows, last row first; "" when it does (#1550). A headset session reads no
## scripted pose, so there it only says it was skipped.
static func pointing_problem(main: Node, menu: DevMenu) -> String:
	var rig: Node = menu.get_parent()
	if rig == null or AimHand.headset_running():
		return "%s: no rig, or a headset session reads no scripted pose" % SKIPPED
	var hand: String = AimHand.hand_on(rig)
	var problem: String = ""
	for step: int in menu.shown_rows().size():
		var line: int = menu.shown_rows().size() - 1 - step
		# From a hand's place between the head and the menu, at the line's centre.
		var target: Vector3 = menu.transform * Vector3(0.0, menu.shown_rows()[line].position.y, 0.0)
		var origin: Vector3 = menu.transform * Vector3(0.15, -0.25, 0.3)
		AimHand.script_pose(rig, hand, Transform3D(Basis.looking_at(target - origin, Vector3.UP), origin))
		MenuAtBase.frame(main, {})
		var want: int = menu.model.rows.visible_rows()[line]
		if problem == "" and menu.model.selected != want:
			problem = "pointing at line %d highlighted row %d, not %d" % [line, menu.model.selected, want]
	AimHand.clear_scripted(rig)
	return problem
