extends RefCounted

## The `menu_plate` check (#1548, CRW-2, CMF-8, DEV-8, decision record 0005),
## lane-c's file under `acceptance/checks/`. In `suites/m6/menu.json`:
##
##     {"id": "menu_plate", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "menu_plate"]}
##
## (The issue named the step `menu_at_base`; #1450's step in `suites/m6/base.json`
## already has that id, and step ids are one per suite.)
##
## After the flight the ship is lost and restart pressed, so the hub opens in
## the room (`hub_room_check.gd`). Then, at each comfort preset in turn, a tap
## opens the menu at the base and A opens its first section, the tallest list.
## The plate must be opaque, clear of every station screen as seen from the
## seat, read from the seat's eye point on the head's heading (the menu follows
## the view, owner's request), its row text at least the base screens' `min_text_deg` tall and its
## corners within the base place's `max_view_deg` (`DevMenuBaseView`). Every
## node drawn over everything that falls behind the plate must be hidden
## (`DevMenuCover`). A screenshot is saved (skipped headless). A tap closes it:
## every such node has its own layers back, and the head, the room and the
## station screens are where they were (CMF-8). The profile and fitting are
## kept in scratch files and the starting preset is put back.

const CHECK: String = "menu_plate"
const HubRoomCheck := preload("res://acceptance/checks/hub_room_check.gd")
const MenuAtBase := preload("res://acceptance/checks/menu_at_base_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_menu_plate_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_menu_plate_fitting.json"
const A: String = "right_button_lower"
const PRESETS: Array[int] = [1, 2, 3, 4]


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var hub: HubWiring = main.get("hub") as HubWiring
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if menu == null or hub == null or comfort == null or level_start == null or level_start.run == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no dev menu, hub, comfort or run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var kept_preset: int = comfort.number
	var verdict: Array = HubRoomCheck.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS and (hub.stations == null or hub.room == null):
		verdict = [AcceptanceReport.RESULT_FAIL, "the hub opened without its room and stations"]
	for preset: int in PRESETS:
		if verdict[0] != AcceptanceReport.RESULT_PASS:
			break
		main.call("set_comfort_preset", preset)
		MenuAtBase.frame(main, {})
		verdict = judge_preset(runner, step.id, menu, hub, preset, measurements)
	if menu.is_open():
		menu.menu.close()
	main.call("set_comfort_preset", kept_preset)
	MenuAtBase.frame(main, {})
	hub.close()
	_remove_scratch()
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	return [AcceptanceReport.RESULT_PASS, "at presets %s the plate stood clear of the stations, %s" %
		[PRESETS, measurements.get("menu_plate_%d" % PRESETS[-1], "")]]


## With the hub open in its room: opens the menu at the base, measures it, closes it.
static func judge_preset(runner: AcceptanceRunner, step_id: String, menu: DevMenuWiring, hub: HubWiring,
		preset: int, measurements: Dictionary) -> Array:
	var main: Node = runner.main
	var top: Node = DevMenuCover.top_of(menu.menu)
	var layers_before: Dictionary[GeometryInstance3D, int] = _over_layers(top, menu.menu)
	var poses_before: Array[Transform3D] = _poses(menu.menu, hub)
	MenuAtBase.tap(main)
	if not menu.is_open() or menu.menu.model.place != DevMenuPlaces.BASE:
		return [AcceptanceReport.RESULT_FAIL, "preset %d: a tap at the base did not open the menu there" % preset]
	MenuAtBase.frame(main, {"buttons": {A: true}})  # The first row is the Comfort section, the tallest list.
	MenuAtBase.frame(main, {})
	var problem: String = _look_problem(menu.menu, hub, top)
	measurements["menu_plate_%d" % preset] = problem if problem != "" else _summary(menu.menu, hub)
	if preset == PRESETS[0]:
		measurements["screenshot_menu_plate"] = _screenshot(runner, step_id)
	MenuAtBase.tap(main)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, "preset %d: %s" % [preset, problem]]
	if menu.is_open():
		return [AcceptanceReport.RESULT_FAIL, "preset %d: the second tap left the menu open" % preset]
	for node: GeometryInstance3D in layers_before:
		if is_instance_valid(node) and node.layers != layers_before[node]:
			return [AcceptanceReport.RESULT_FAIL, "preset %d: %s did not get its layers back" % [preset, node.name]]
	if _poses(menu.menu, hub) != poses_before:
		return [AcceptanceReport.RESULT_FAIL, "preset %d: opening and closing the menu moved the head, room or a screen" % preset]
	return [AcceptanceReport.RESULT_PASS, ""]


## Why the open menu at the base does not stand clear and read; "" when it does.
static func _look_problem(menu: DevMenu, hub: HubWiring, top: Node) -> String:
	var rig: Node = menu.get_parent()
	var seat: Transform3D = _view_seat(menu, hub)
	var plate: MeshInstance3D = menu.plate()
	var material: BaseMaterial3D = plate.material_override as BaseMaterial3D
	if not plate.visible or material == null or material.albedo_color.a < 1.0:
		return "the plate is not shown opaque"
	var overlap: String = DevMenuBaseView.overlap(menu, hub.stations, rig, seat.origin)
	if overlap != "":
		return overlap
	var look: Dictionary = HubScreenLook.load_file()
	var reads: String = DevMenuBaseView.problem(menu, rig, seat, float(look["min_text_deg"]), float(look["cap_height_ratio"]))
	if reads != "":
		return reads
	var into_top: Transform3D = HubScreenMeasure.in_space_of(rig as Node3D, top)
	var eye: Vector3 = (into_top * menu.eye()).origin
	var plate_at: Transform3D = HubScreenMeasure.in_space_of(plate, top)
	for node: GeometryInstance3D in _over_layers(top, menu):
		if DevMenuCover.falls_behind(eye, plate_at, DevMenuCover.corners_of(node, top)) and not menu.cover.is_hidden(node):
			return "%s falls behind the plate and still draws over it" % node.get_path()
	return ""


## The seat's eye point turned to the head's heading: the menu follows the
## view at the base (owner's request), so it is read from there.
static func _view_seat(menu: DevMenu, hub: HubWiring) -> Transform3D:
	return Transform3D(ViewFollow.level(menu.eye()).basis, hub.room.transform.origin)


static func _summary(menu: DevMenu, hub: HubWiring) -> String:
	var rig: Node = menu.get_parent()
	var seat: Transform3D = _view_seat(menu, hub)
	return "text %.2f°, widest corner %.1f°, %d hidden behind the plate" % [
		DevMenuBaseView.smallest_text_deg(menu, rig, seat, float(HubScreenLook.load_file()["cap_height_ratio"])),
		DevMenuBaseView.widest_corner_deg(menu, rig, seat), menu.cover.hidden().size()]


## Every node under `top` but the menu's own that draws over the plate, with its layers now.
static func _over_layers(top: Node, menu: DevMenu) -> Dictionary[GeometryInstance3D, int]:
	var found: Dictionary[GeometryInstance3D, int] = {}
	for child: Node in top.find_children("*", "GeometryInstance3D", true, false):
		var node: GeometryInstance3D = child as GeometryInstance3D
		if node != menu and not menu.is_ancestor_of(node) and DevMenuCover.draws_over(node):
			found[node] = node.layers
	return found


## The head, the room and every station screen, in the rig's space.
static func _poses(menu: DevMenu, hub: HubWiring) -> Array[Transform3D]:
	var rig: Node = menu.get_parent()
	var poses: Array[Transform3D] = [menu.eye(), hub.room.transform]
	for id: String in hub.stations.ids:
		poses.append(HubScreenMeasure.in_space_of(hub.stations.screen(id), rig))
	return poses


## Draws the frame and saves it; returns the path, or why there is none.
static func _screenshot(runner: AcceptanceRunner, step_id: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped: %s" % str(got)
	var folder: String = runner.screenshots.dir.path_join(CHECK)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s_base.png" % step_id)
	var error: Error = (got as Image).save_png(path)
	return path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
