extends RefCounted

## A light the budget holds at zero energy is out of the renderer (#2634, GFX-4,
## PRF-2, PRF-8), while its node's `visible` stays its owner's wish, so it can
## join again. What the renderer holds is asked of the renderer itself: its
## cull finds only instances it still pairs with meshes.

const FRAME_S: float = 1.0 / 90.0
const ENERGY: float = 2.0
const EVERYWHERE: AABB = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)


## A scene with a budget and lamps on the X axis, 1 m apart from x 1, whose
## instances sit in a renderer scenario of their own (tests have no tree to put
## them in one). The headless renderer keeps no lights and knows no sizes, so
## each instance stands for a mesh with a box set by hand; only whether it is
## held matters. `end` frees all.
class Stage:
	extends RefCounted

	var root: Node3D = Node3D.new()
	var budget: LightBudget = LightBudget.new()
	var lamps: Array[Light3D] = []
	var scenario: RID = RenderingServer.scenario_create()
	var box: BoxMesh = BoxMesh.new()

	func _init(count: int) -> void:
		root.add_child(budget)
		for index: int in count:
			var lamp: OmniLight3D = OmniLight3D.new()
			lamp.position = Vector3(float(index + 1), 0.0, 0.0)
			root.add_child(lamp)
			RenderingServer.instance_set_base(lamp.get_instance(), box.get_rid())
			RenderingServer.instance_set_custom_aabb(lamp.get_instance(), box.get_aabb())
			RenderingServer.instance_set_scenario(lamp.get_instance(), scenario)
			RenderingServer.instance_set_transform(lamp.get_instance(), lamp.transform)
			LightBudget.want(lamp, ENERGY)
			lamps.append(lamp)

	func step(viewer: Vector3) -> void:
		budget.step(lamps, FRAME_S, viewer)

	func settle(viewer: Vector3) -> void:
		for frame: int in ceili(budget.fade_seconds / FRAME_S) * 3:
			step(viewer)

	## Which lamps the renderer holds, by index.
	func held() -> Array[int]:
		var ids: PackedInt64Array = RenderingServer.instances_cull_aabb(EVERYWHERE, scenario)
		var found: Array[int] = []
		for index: int in lamps.size():
			if ids.has(lamps[index].get_instance_id()):
				found.append(index)
		return found

	func lit() -> Array[int]:
		var found: Array[int] = []
		for index: int in lamps.size():
			if lamps[index].light_energy > 0.0:
				found.append(index)
		return found

	func end() -> void:
		root.free()
		RenderingServer.free_rid(scenario)


func test_after_a_step_the_renderer_holds_only_lights_with_energy() -> String:
	var stage: Stage = Stage.new(15)
	var problem: String = "" if stage.held().size() == 15 else "before the budget %s held" % [stage.held()]
	var frames: int = ceili(stage.budget.fade_seconds / FRAME_S) * 3
	for frame: int in frames * 2:
		# Half way the viewer goes to the far end, so every slot changes hands.
		stage.step(Vector3.ZERO if frame < frames else Vector3(16.0, 0.0, 0.0))
		if problem == "" and stage.held() != stage.lit():
			problem = "frame %d: the renderer holds %s, lit are %s" % [frame, stage.held(), stage.lit()]
		if problem == "" and stage.held().size() > stage.budget.slots():
			problem = "frame %d: %d held" % [frame, stage.held().size()]
	if problem == "" and stage.held() != ([9, 10, 11, 12, 13, 14] as Array[int]):
		problem = "ended with %s held" % [stage.held()]
	for lamp: Light3D in stage.lamps:
		if problem == "" and not lamp.visible:
			problem = "the budget hid a lamp's node, which is its owner's to hide"
	stage.end()
	return problem


func test_a_light_that_leaves_and_comes_back_fades_in_again() -> String:
	var stage: Stage = Stage.new(7)
	stage.settle(Vector3.ZERO)
	stage.settle(Vector3(8.0, 0.0, 0.0))
	var problem: String = "" if not stage.held().has(0) and stage.lamps[0].light_energy == 0.0 else "the first lamp did not leave"
	var most_step: float = ENERGY * FRAME_S / stage.budget.fade_seconds + 0.0001
	var before: float = 0.0
	for frame: int in ceili(stage.budget.fade_seconds / FRAME_S) * 3:
		stage.step(Vector3.ZERO)
		var energy: float = stage.lamps[0].light_energy
		if problem == "" and (energy < before or energy - before > most_step):
			problem = "frame %d: went %s to %s" % [frame, before, energy]
		if problem == "" and stage.held().has(0) != (energy > 0.0):
			problem = "frame %d: energy %s, held %s" % [frame, energy, stage.held().has(0)]
		before = energy
	if problem == "" and before != ENERGY:
		problem = "came back to %s" % before
	stage.end()
	return problem


## The engine shows a light's instance whenever its node or a parent is shown;
## a dark one must not stay drawn.
func test_a_dark_light_stays_out_when_the_engine_shows_it() -> String:
	var stage: Stage = Stage.new(1)
	var lamp: Light3D = stage.lamps[0]
	stage.budget.step(stage.lamps, 0.0, Vector3.ZERO)  # No time passed: dark.
	RenderingServer.instance_set_visible(lamp.get_instance(), true)
	lamp.visibility_changed.emit()
	var problem: String = "" if stage.held().is_empty() else "held after its node was shown"
	RenderingServer.instance_set_visible(lamp.get_instance(), true)
	stage.budget._on_node_added(lamp)
	if problem == "" and not stage.held().is_empty():
		problem = "held after it entered the tree"
	stage.step(Vector3.ZERO)
	lamp.visibility_changed.emit()
	if problem == "" and stage.held().size() != 1:
		problem = "a light with energy %s is not held" % lamp.light_energy
	stage.end()
	return problem


func test_a_light_its_owner_hid_stays_hidden() -> String:
	var stage: Stage = Stage.new(2)
	stage.settle(Vector3.ZERO)
	stage.lamps[0].visible = false
	stage.settle(Vector3.ZERO)
	var problem: String = "" if stage.held() == ([1] as Array[int]) else "hidden lamp: %s held" % [stage.held()]
	if problem == "" and LightBudgetDraw.drawn(stage.lamps[0]):
		problem = "a hidden lamp counts as drawn"
	stage.lamps[0].visible = true
	stage.settle(Vector3.ZERO)
	if problem == "" and stage.held() != ([0, 1] as Array[int]):
		problem = "shown again: %s held" % [stage.held()]
	stage.end()
	return problem


## `LightReach` counts what the renderer works out: a light the budget holds
## dark costs a wall nothing, so only the lit ones are counted.
func test_a_wall_piece_does_not_pay_for_a_dark_light() -> String:
	var stage: Stage = Stage.new(15)
	var view: LevelView = LevelView.new()
	view.build(BoxUnion.new([BoxBounds.new(Vector3(-20, -20, -20), Vector3(20, 20, 20))] as Array[BoxBounds]))
	var before: PackedInt32Array = LightReach.lights_per_piece(view, stage.lamps)
	stage.settle(Vector3.ZERO)
	var after: PackedInt32Array = LightReach.lights_per_piece(view, stage.lamps)
	var slots: int = stage.budget.slots()
	view.free()
	stage.end()
	if before != PackedInt32Array([15]) or after != PackedInt32Array([slots]):
		return "the room pays for %s, then %s; want [15], then [%d]" % [before, after, slots]
	return ""


func test_without_a_budget_a_dark_light_is_drawn_again_by_want() -> String:
	var stage: Stage = Stage.new(1)
	stage.budget.step(stage.lamps, 0.0, Vector3.ZERO)
	LightBudget.want(stage.lamps[0], ENERGY)  # Outside a tree: straight through.
	var held: int = stage.held().size()
	stage.end()
	return "" if held == 1 else "asked for %s without a budget and still hidden" % ENERGY
