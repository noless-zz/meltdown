extends RefCounted

## `LightBudget` (#1592, GFX-4, PRF-2, PRF-8): of 15 lights at most the budget's
## slots stay lit once the fade is done, and never more on any frame; the
## headlight and the cockpit lamp, outside the budget, are always kept; a kept
## light gets exactly the energy its owner asked for; and no energy jumps by
## more than one fade step a frame.

const FRAME_S: float = 1.0 / 90.0
const ENERGY: float = 2.0


## A scene holding a budget from the shipped file; the caller frees it. The
## test runner has no scene tree, so tests hand the budget its lights.
static func _scene() -> Node3D:
	var scene: Node3D = Node3D.new()
	scene.name = "LightBudgetTest"
	scene.add_child(LightBudget.new())
	return scene


static func _budget(scene: Node3D) -> LightBudget:
	return scene.get_node(LightBudget.NODE_NAME) as LightBudget


static func _lights(lamps: Array[OmniLight3D]) -> Array[Light3D]:
	var all: Array[Light3D] = []
	all.assign(lamps)
	return all


## Budgeted lamps on the X axis at `xs`, each wanting ENERGY.
static func _lamps(scene: Node3D, xs: Array[float]) -> Array[OmniLight3D]:
	var lamps: Array[OmniLight3D] = []
	for x: float in xs:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = Vector3(x, 0.0, 0.0)
		scene.add_child(lamp)
		LightBudget.want(lamp, ENERGY)
		lamps.append(lamp)
	return lamps


static func _fifteen() -> Array[float]:
	var xs: Array[float] = []
	for index: int in 15:
		xs.append(float(index + 1))
	return xs


static func _lit(lamps: Array[OmniLight3D]) -> int:
	var count: int = 0
	for lamp: OmniLight3D in lamps:
		count += 1 if lamp.visible and lamp.light_energy > 0.0 else 0
	return count


func test_the_shipped_file_keeps_eight_with_two_reserved() -> String:
	var budget: LightBudget = LightBudget.new()
	var problem: String = budget.look_error
	if problem == "" and (budget.max_in_view != 8 or budget.reserved_slots != 2 or budget.slots() != 6):
		problem = "read %d in view, %d reserved, %d slots" % [budget.max_in_view, budget.reserved_slots, budget.slots()]
	if problem == "" and not (budget.fade_seconds > 0.0):
		problem = "fade %s" % budget.fade_seconds
	budget.free()
	return problem


func test_fifteen_candidates_leave_at_most_the_slots_lit_on_every_frame() -> String:
	var scene: Node3D = _scene()
	var budget: LightBudget = _budget(scene)
	var lamps: Array[OmniLight3D] = _lamps(scene, _fifteen())
	var problem: String = ""
	var frames: int = ceili(budget.fade_seconds / FRAME_S) * 3
	for frame: int in frames:
		if problem != "":
			break
		budget.step(_lights(lamps), FRAME_S, Vector3.ZERO)
		if _lit(lamps) > budget.slots():
			problem = "frame %d: %d lit, budget %d" % [frame, _lit(lamps), budget.slots()]
	if problem == "" and _lit(lamps) != budget.slots():
		problem = "%d lit once the fade is done, want %d" % [_lit(lamps), budget.slots()]
	for index: int in lamps.size():
		var lit: bool = lamps[index].light_energy > 0.0
		if problem == "" and lit != (index < budget.slots()):
			problem = "lamp at x %d lit %s; the nearest %d should be" % [index + 1, lit, budget.slots()]
	scene.free()
	return problem


func test_headlight_and_cockpit_lamp_are_always_kept() -> String:
	var scene: Node3D = _scene()
	var budget: LightBudget = _budget(scene)
	var headlight: Headlight = Headlight.new()
	scene.add_child(headlight)
	var cockpit: OmniLight3D = OmniLight3D.new()  # The cockpit lamp: never handed to the budget.
	cockpit.light_energy = 0.7
	scene.add_child(cockpit)
	var head_energy: float = headlight.light_energy
	var lamps: Array[OmniLight3D] = _lamps(scene, _fifteen())
	var problem: String = ""
	for frame: int in ceili(budget.fade_seconds / FRAME_S) * 2:
		budget.step(_lights(lamps), FRAME_S, Vector3(100.0, 0.0, 0.0))  # Far from all, nearest the last lamps.
		var total: int = _lit(lamps) + (1 if headlight.light_energy > 0.0 else 0) \
			+ (1 if cockpit.light_energy > 0.0 else 0)
		if headlight.light_energy != head_energy or not is_equal_approx(cockpit.light_energy, 0.7):
			problem = "frame %d: headlight %s, cockpit lamp %s" % [frame, headlight.light_energy, cockpit.light_energy]
		elif total > budget.max_in_view:
			problem = "frame %d: %d lights lit, limit %d" % [frame, total, budget.max_in_view]
		if problem != "":
			break
	if problem == "" and headlight.is_in_group(LightBudget.LIGHTS_GROUP):
		problem = "the headlight was handed to the budget"
	scene.free()
	return problem


func test_a_kept_light_gets_exactly_the_energy_asked_for() -> String:
	var scene: Node3D = _scene()
	var budget: LightBudget = _budget(scene)
	var lamps: Array[OmniLight3D] = _lamps(scene, [3.0, 1.0] as Array[float])
	for frame: int in ceili(budget.fade_seconds / FRAME_S) + 2:
		budget.step(_lights(lamps), FRAME_S, Vector3.ZERO)
	LightBudget.want(lamps[0], 1.37)  # A pulse, as the reactor asks each frame.
	var problem: String = ""
	if not is_equal_approx(lamps[0].light_energy, 1.37) or lamps[1].light_energy != ENERGY:
		problem = "energies %s and %s, asked 1.37 and %s" % [lamps[0].light_energy, lamps[1].light_energy, ENERGY]
	budget.step(_lights(lamps), FRAME_S, Vector3.ZERO)
	if problem == "" and not is_equal_approx(lamps[0].light_energy, 1.37):
		problem = "after a frame %s, asked 1.37" % lamps[0].light_energy
	scene.free()
	return problem


func test_fades_have_no_jump_and_a_joining_light_waits_for_the_leaving_one() -> String:
	var scene: Node3D = _scene()
	var budget: LightBudget = _budget(scene)
	var xs: Array[float] = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0]
	var lamps: Array[OmniLight3D] = _lamps(scene, xs)
	var fade_frames: int = ceili(budget.fade_seconds / FRAME_S)
	for frame: int in fade_frames + 2:
		budget.step(_lights(lamps), FRAME_S, Vector3.ZERO)
	# The viewer moves to the far end: x 1 leaves the nearest six, x 7 joins.
	var step: float = ENERGY * FRAME_S / budget.fade_seconds
	var before: Array[float] = []
	for lamp: OmniLight3D in lamps:
		before.append(lamp.light_energy)
	var problem: String = "" if before[6] == 0.0 and before[0] == ENERGY else "start: %s" % [before]
	var joined_at: int = -1
	var left_at: int = -1
	for frame: int in fade_frames * 3:
		if problem != "":
			break
		budget.step(_lights(lamps), FRAME_S, Vector3(8.0, 0.0, 0.0))
		for index: int in lamps.size():
			var energy: float = lamps[index].light_energy
			if absf(energy - before[index]) > step + 0.0001:
				problem = "frame %d: lamp %d went %s to %s, step %s" % [frame, index, before[index], energy, step]
			before[index] = energy
		if left_at < 0 and lamps[0].light_energy == 0.0:
			left_at = frame
		if joined_at < 0 and lamps[6].light_energy > 0.0:
			joined_at = frame
		if problem == "" and _lit(lamps) > budget.slots():
			problem = "frame %d: %d lit" % [frame, _lit(lamps)]
	if problem == "" and (left_at < fade_frames - 2 or joined_at < left_at):
		problem = "x 1 dark at frame %d, x 7 lit from frame %d" % [left_at, joined_at]
	if problem == "" and (lamps[6].light_energy != ENERGY or lamps[0].light_energy != 0.0):
		problem = "ended at %s and %s" % [lamps[6].light_energy, lamps[0].light_energy]
	scene.free()
	return problem


func test_hidden_lights_get_no_slot() -> String:
	var scene: Node3D = _scene()
	var budget: LightBudget = _budget(scene)
	var lamps: Array[OmniLight3D] = _lamps(scene, [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0] as Array[float])
	lamps[0].visible = false
	for frame: int in ceili(budget.fade_seconds / FRAME_S) + 2:
		budget.step(_lights(lamps), FRAME_S, Vector3.ZERO)
	var problem: String = ""
	if lamps[0].light_energy != 0.0 or lamps[6].light_energy != ENERGY:
		problem = "hidden lamp %s, seventh lamp %s" % [lamps[0].light_energy, lamps[6].light_energy]
	scene.free()
	return problem


func test_a_new_light_starts_dark_and_fades_in() -> String:
	var scene: Node3D = _scene()
	var budget: LightBudget = _budget(scene)
	var lamps: Array[OmniLight3D] = _lamps(scene, [1.0] as Array[float])
	budget.step(_lights(lamps), 0.0, Vector3.ZERO)  # A frame of no time: nothing fades.
	var problem: String = "" if lamps[0].light_energy == 0.0 else "%s before any fade" % lamps[0].light_energy
	budget.step(_lights(lamps), FRAME_S, Vector3.ZERO)
	if problem == "" and not (lamps[0].light_energy > 0.0 and lamps[0].light_energy < ENERGY):
		problem = "one frame in: %s" % lamps[0].light_energy
	scene.free()
	return problem


func test_main_scene_holds_one_budget() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	var budget: LightBudget = main.get_node_or_null(LightBudget.NODE_NAME) as LightBudget
	var problem: String = "" if budget != null and budget.is_in_group(LightBudget.GROUP) else "no LightBudget under Main"
	main.free()
	return problem


func test_without_a_budget_the_energy_goes_straight_through() -> String:
	var lamp: OmniLight3D = OmniLight3D.new()
	LightBudget.want(lamp, 1.5)
	var problem: String = "" if lamp.light_energy == 1.5 else "energy %s" % lamp.light_energy
	LightBudget.want(lamp, -1.0)
	if problem == "" and lamp.light_energy != 0.0:
		problem = "a negative ask gave %s" % lamp.light_energy
	lamp.free()
	return problem


func test_scene_bolt_and_reactor_lights_go_through_the_budget() -> String:
	var scene: Node3D = _scene()
	var lamps: Array[Dictionary] = [{"position": Vector3.ONE, "color": Color.WHITE, "range": 5.0, "energy": 3.0}]
	var placed: SceneLights = SceneLights.place(scene, lamps)
	var reactor: ReactorView = ReactorView.new()
	scene.add_child(reactor)
	reactor.show_state(Vector3.ZERO, 2.0, 1.0, false, 0.0)
	var host: Node3D = Node3D.new()
	scene.add_child(host)
	var bolts: BoltLights = BoltLights.new(host)
	bolts.light_nearest([Vector3.ZERO] as Array[Vector3], [true] as Array[bool], 1, 5.0, 1.5, Color.WHITE)
	var problem: String = ""
	var wanted: Array[float] = [3.0, reactor.light().light_energy, 1.5]
	var handed: Array[Light3D] = [placed.get_child(0), reactor.light(), bolts.light(0)]
	for index: int in handed.size():
		var light: Light3D = handed[index]
		if not light.is_in_group(LightBudget.LIGHTS_GROUP) or not wanted[index] > 0.0 \
				or LightBudget.wanted_of(light) != wanted[index]:
			problem = "%s: in the budget %s, wanted %s" % [light.name,
				light.is_in_group(LightBudget.LIGHTS_GROUP), LightBudget.wanted_of(light)]
			break
	scene.free()
	return problem


func test_a_bad_look_file_is_refused() -> String:
	var cases: Dictionary = {
		"[]": "JSON object",
		"{\"max_in_view\": 8, \"reserved_slots\": 2}": "missing \"fade_seconds\"",
		"{\"max_in_view\": 8.5, \"reserved_slots\": 2, \"fade_seconds\": 0.25}": "whole number",
		"{\"max_in_view\": 8, \"reserved_slots\": 8, \"fade_seconds\": 0.25}": "under \"max_in_view\"",
		"{\"max_in_view\": 8, \"reserved_slots\": 2, \"fade_seconds\": 0.0}": "from 0.05",
		"{\"max_in_view\": 8, \"reserved_slots\": 2, \"fade_seconds\": 0.25, \"x\": 1}": "unknown key",
	}
	for text: String in cases:
		var look: Dictionary = LightBudgetLook.parse(text)
		if not str(look.get("error", "")).contains(cases[text]):
			return "%s gave %s" % [text, look]
	var shipped: Dictionary = LightBudgetLook.parse(FileAccess.get_file_as_string(LightBudgetLook.DEFAULT_FILE))
	return "" if shipped == LightBudgetLook.FALLBACK else "the shipped file reads %s, the fallback is %s" % [shipped, LightBudgetLook.FALLBACK]
