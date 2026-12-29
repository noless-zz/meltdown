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
## pilot's eye on the head's heading (the menu is around him, owner's request,
## #3037), its row text at least the base screens' `min_text_deg` tall and its
## corners within the base place's `max_view_deg` (`DevMenuBaseView`). Every
## node drawn over everything that falls behind the plate must be hidden
## (`DevMenuCover`). A screenshot is saved (skipped headless). A tap closes it:
## every such node has its own layers back, and the head, the room and the
## station screens are where they were (CMF-8). The profile and fitting are
## kept in scratch files and the starting preset is put back.

const CHECK: String = "menu_plate"
const MenuAtBase := preload("res://acceptance/checks/menu_at_base_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_menu_plate_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_menu_plate_fitting.json"
const A: String = "right_button_lower"
const PRESETS: Array[int] = [1, 2, 3, 4]


## The nodes drawn over everything, with their layers, and the head's, room's and screens' poses before the menu opened.
var _layers_before: Dictionary[GeometryInstance3D, int] = {}
var _poses_before: Array[Transform3D] = []


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## In steps with drawn frames between, so the picture has its words (#3232).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var main: Node = runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	if menu != null and comfort != null:
		frames.on_end(_put_back.bind(main, menu, comfort.number))
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin_lost(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	if base.problem == "" and (menu == null or comfort == null):
		base.problem = "the scene has no dev menu or comfort"
	var check: RefCounted = new()
	frames.results[CHECK + "_work"] = check  # A Callable of a RefCounted does not keep it.
	var steps: Array[Callable] = [base.lose_run, base.arrive]
	for preset: int in PRESETS:
		var open: Callable = check._open.bind(base, preset)
		if preset == PRESETS[0]:
			steps.append_array(AcceptancePicture.show_and_take(base, CHECK, "%s_base.png" % step.id, "screenshot_menu_plate", open))
		else:
			steps.append(open)
		steps.append(check._close.bind(base, preset))
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _put_back(main: Node, menu: DevMenuWiring, preset: int) -> void:
	if menu.is_open():
		menu.menu.close()
	main.call("set_comfort_preset", preset)
	MenuAtBase.frame(main, {})


## With the hub open in its room: opens the menu's first section at the base on `preset`.
func _open(base: AcceptanceDrawnBase, preset: int) -> String:
	var main: Node = base.runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	if base.hub.stations == null or base.hub.room == null:
		return "the hub opened without its room and stations"
	main.call("set_comfort_preset", preset)
	MenuAtBase.frame(main, {})
	_layers_before = _over_layers(DevMenuCover.top_of(menu.menu), menu.menu)
	_poses_before = _poses(menu.menu, base.hub)
	MenuAtBase.tap(main)
	if not menu.is_open() or menu.menu.model.place != DevMenuPlaces.BASE:
		return "preset %d: a tap at the base did not open the menu there" % preset
	MenuAtBase.frame(main, {"buttons": {A: true}})  # The first row is the Comfort section, the tallest list.
	MenuAtBase.frame(main, {})
	return ""


## Measures the open menu, closes it and sees that everything is as it was.
func _close(base: AcceptanceDrawnBase, preset: int) -> String:
	var main: Node = base.runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var problem: String = _look_problem(menu.menu, base.hub, DevMenuCover.top_of(menu.menu))
	base.measured["menu_plate_%d" % preset] = problem if problem != "" else _summary(menu.menu)
	MenuAtBase.tap(main)
	if problem != "":
		return "preset %d: %s" % [preset, problem]
	if menu.is_open():
		return "preset %d: the second tap left the menu open" % preset
	for node: GeometryInstance3D in _layers_before:
		if is_instance_valid(node) and node.layers != _layers_before[node]:
			return "preset %d: %s did not get its layers back" % [preset, node.name]
	if _poses(menu.menu, base.hub) != _poses_before:
		return "preset %d: opening and closing the menu moved the head, room or a screen" % preset
	base.summary = "at presets %s the plate stood clear of the stations, %s" % [PRESETS, base.measured["menu_plate_%d" % preset]]
	return ""


## Why the open menu at the base does not stand clear and read; "" when it does.
static func _look_problem(menu: DevMenu, hub: HubWiring, top: Node) -> String:
	var rig: Node = menu.get_parent()
	var from: Transform3D = _view_eye(menu)
	var plate: MeshInstance3D = menu.plate()
	var material: BaseMaterial3D = plate.material_override as BaseMaterial3D
	if not plate.visible or material == null or material.albedo_color.a < 1.0:
		return "the plate is not shown opaque"
	var overlap: String = DevMenuBaseView.overlap(menu, hub.stations, rig, from.origin)
	if overlap != "":
		return overlap
	var look: Dictionary = HubScreenLook.load_file()
	var reads: String = DevMenuBaseView.problem(menu, rig, from, float(look["min_text_deg"]), float(look["cap_height_ratio"]))
	if reads != "":
		return reads
	var into_top: Transform3D = HubScreenMeasure.in_space_of(rig as Node3D, top)
	var eye: Vector3 = (into_top * menu.eye()).origin
	var plate_at: Transform3D = HubScreenMeasure.in_space_of(plate, top)
	for node: GeometryInstance3D in _over_layers(top, menu):
		if DevMenuCover.falls_behind(eye, plate_at, DevMenuCover.corners_of(node, top)) and not menu.cover.is_hidden(node):
			return "%s falls behind the plate and still draws over it" % node.get_path()
	return ""


## The pilot's eye turned to the head's heading: where the menu is read from.
static func _view_eye(menu: DevMenu) -> Transform3D:
	return ViewFollow.level(menu.eye())


static func _summary(menu: DevMenu) -> String:
	var rig: Node = menu.get_parent()
	var from: Transform3D = _view_eye(menu)
	return "text %.2f°, widest corner %.1f°, %d hidden behind the plate" % [
		DevMenuBaseView.smallest_text_deg(menu, rig, from, float(HubScreenLook.load_file()["cap_height_ratio"])),
		DevMenuBaseView.widest_corner_deg(menu, rig, from), menu.cover.hidden().size()]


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
		poses.append(HubScreenMeasure.in_space_of(hub.stations.front(id), rig))
	return poses
