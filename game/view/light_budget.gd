class_name LightBudget
extends Node

## The dynamic light budget (#1592, GFX-4, PRF-2, PRF-8): at most
## `max_in_view` dynamic lights in view, the headlight and the cockpit lamp
## included. Those two are never handled here and so are always kept; their
## `reserved_slots` come off the top, and the budget lights at most the rest of
## its own lights, nearest the camera first.
##
## Owners (`SceneLights`, `BoltLights` for `ProjectileView`, `ReactorView`)
## never set a budgeted light's energy themselves: they hand the energy they
## want to `want`, as often as they like. The budget writes `wanted * level`,
## where the level fades from 0 to 1 over `fade_seconds` for a light joining
## the kept set and back to 0 for one leaving it, so no lamp pops. A joining
## light starts only once a leaving one is fully dark, so the count of lit
## lights never passes the budget on any frame, mid-fade included. A light at
## zero energy is hidden from the renderer, which would else still work it out
## on every pixel (`LightBudgetDraw`, #2634); its `visible` stays the owner's.
##
## Without a budget in the tree (unit tests of one owner, the hub) `want`
## writes the energy straight through, as before #1592. One budget lives in
## the main scene. Pure view: it reads light and camera positions and writes
## only light energies and whether the renderer takes them, never simulation
## state (MP-2).

const NODE_NAME: String = "LightBudget"
## The budget itself, so an owner can find it from any of its lights.
const GROUP: StringName = &"meltdown_light_budget"
## Every light an owner has handed to `want`.
const LIGHTS_GROUP: StringName = &"meltdown_budgeted_lights"
const META_WANTED: StringName = &"light_budget_wanted"
const META_LEVEL: StringName = &"light_budget_level"

## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""
## Dynamic lights allowed in view in all (GFX-4).
var max_in_view: int = LightBudgetLook.FALLBACK["max_in_view"]
## Lights outside the budget that are always kept: headlight, cockpit lamp.
var reserved_slots: int = LightBudgetLook.FALLBACK["reserved_slots"]
## Seconds a light takes to fade fully in or out.
var fade_seconds: float = LightBudgetLook.FALLBACK["fade_seconds"]
## Energies the last `step` wrote; a steady frame writes none (#2324).
var energy_writes: int = 0
## The choice of lights, made again only when a candidate, its place or the
## viewer changed (#2445); `picker.picks` counts the times it was.
var picker: LightBudgetPick = LightBudgetPick.new()

## `WatchEye.cuts` at the last step (#3196).
var _cut: int = WatchEye.cuts

# Each frame's lists, kept between frames and filled in place (#2445).
var _all: Array[Light3D] = []
var _visible: Array[bool] = []
var _wanting: Array[Light3D] = []
var _points: PackedVector3Array = PackedVector3Array()


func _init() -> void:
	name = NODE_NAME
	add_to_group(GROUP)
	load_look()


func _enter_tree() -> void:
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	# Lights handed over before the budget arrived wrote their energy straight.
	for light: Light3D in lights():
		_apply(light)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _process(delta: float) -> void:
	ViewPartTimes.begin()
	var camera: Camera3D = WatchEye.of(self)
	advance(delta, WatchEye.point_of(camera) if camera != null else Vector3.ZERO)
	ViewPartTimes.lap(&"light_budget")


## Applies the look file at `path`. A missing or rejected file keeps the
## built-in numbers, sets `look_error` and pushes a warning naming the field.
## Returns `look_error`.
func load_look(path: String = LightBudgetLook.DEFAULT_FILE) -> String:
	var values: Dictionary = LightBudgetLook.parse(FileAccess.get_file_as_string(path)) \
		if FileAccess.file_exists(path) else {"error": "file not found"}
	look_error = ""
	if values.has("error"):
		look_error = "%s: %s" % [path, values["error"]]
		push_warning("LightBudget uses the built-in numbers; %s" % look_error)
		values = LightBudgetLook.FALLBACK
	max_in_view = int(values["max_in_view"])
	reserved_slots = int(values["reserved_slots"])
	fade_seconds = float(values["fade_seconds"])
	return look_error


## Hands `light` the energy its owner wants. With a budget in the light's tree
## the light gets that energy scaled by its fade level; without one, all of it.
static func want(light: Light3D, energy: float) -> void:
	light.set_meta(META_WANTED, maxf(energy, 0.0))
	if not light.is_in_group(LIGHTS_GROUP):
		light.add_to_group(LIGHTS_GROUP)
	if find(light) != null:
		_apply(light)
	else:
		light.light_energy = maxf(energy, 0.0)
		LightBudgetDraw.set_dark(light, false)


## The budget in `node`'s tree, or null.
static func find(node: Node) -> LightBudget:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group(GROUP) as LightBudget


## The energy `light`'s owner last asked for, or 0.
static func wanted_of(light: Light3D) -> float:
	return float(light.get_meta(META_WANTED, 0.0))


## How far `light` is faded in, 0 to 1; a light the budget has not lit is 0.
static func level_of(light: Light3D) -> float:
	return float(light.get_meta(META_LEVEL, 0.0))


## Budgeted lights it may light at once.
func slots() -> int:
	return maxi(max_in_view - reserved_slots, 0)


## Every budgeted light in this tree.
func lights() -> Array[Light3D]:
	var found: Array[Light3D] = []
	if not is_inside_tree():
		return found
	for node: Node in get_tree().get_nodes_in_group(LIGHTS_GROUP):
		if node is Light3D:
			found.append(node as Light3D)
	return found


## Budgeted lights shown, wanting energy and so worth lighting.
static func candidates(all: Array[Light3D]) -> Array[Light3D]:
	var wanting: Array[Light3D] = []
	for light: Light3D in all:
		if shown(light) and wanted_of(light) > 0.0:
			wanting.append(light)
	return wanting


## The at most `count` of `wanting` nearest `viewer`, nearest first. Equal
## distances keep the order of `wanting`, so the choice is the same each frame.
## The reference sort: `step` makes the same choice through `LightBudgetPick`.
static func nearest(wanting: Array[Light3D], viewer: Vector3, count: int) -> Array[Light3D]:
	var order: Array[int] = []
	var distances: Array[float] = []
	for index: int in wanting.size():
		order.append(index)
		distances.append(viewer.distance_squared_to(where(wanting[index])))
	order.sort_custom(func(a: int, b: int) -> bool:
		return distances[a] < distances[b] or (distances[a] == distances[b] and a < b))
	var kept: Array[Light3D] = []
	for index: int in order.slice(0, maxi(count, 0)):
		kept.append(wanting[index])
	return kept


## Moves every fade on by `seconds`, keeping the lights nearest `viewer`, and
## writes each budgeted light's energy.
func advance(seconds: float, viewer: Vector3) -> void:
	var count: int = 0
	if is_inside_tree():
		var nodes: Array[Node] = get_tree().get_nodes_in_group(LIGHTS_GROUP)
		_all.resize(nodes.size())
		for node: Node in nodes:
			if node is Light3D:
				_all[count] = node as Light3D
				count += 1
	_all.resize(count)
	step(_all, seconds, viewer)


## `advance` for the lights `all`; public so tests can drive it without a tree.
## Each light's parents are walked once a frame, and only an energy that
## changed is written: both cost every frame in a lit level (#2324).
## The choice is `nearest`'s, made by `picker` and only when it changed; no
## list is built afresh on a frame (#2445). When the eye jumps (`WatchEye`) the
## fades jump too: nothing seen before is still in view to pop.
func step(all: Array[Light3D], seconds: float, viewer: Vector3) -> void:
	if _cut != WatchEye.cuts:
		_cut = WatchEye.cuts
		seconds = maxf(seconds, fade_seconds)
	_visible.resize(all.size())
	_wanting.resize(all.size())
	_points.resize(all.size())
	var wanted: int = 0
	for index: int in all.size():
		var light: Light3D = all[index]
		_visible[index] = shown(light)
		if _visible[index] and wanted_of(light) > 0.0:
			_wanting[wanted] = light
			# The watched ship's headlight comes first (#3196).
			_points[wanted] = where(light) if light.get_instance_id() != WatchEye.lamp_id else viewer
			wanted += 1
	picker.pick(_wanting, _points, wanted, viewer, slots())
	var kept: Array[Light3D] = picker.kept
	var fade: float = maxf(seconds, 0.0) / fade_seconds
	var lit: int = 0
	# Leaving lights first, so one that goes dark now frees its slot this frame.
	for index: int in all.size():
		var light: Light3D = all[index]
		if not _visible[index]:
			light.set_meta(META_LEVEL, 0.0)  # Hidden, so nothing shows the drop.
		elif not kept.has(light):
			light.set_meta(META_LEVEL, maxf(level_of(light) - fade, 0.0))
		if _visible[index] and level_of(light) > 0.0:
			lit += 1
	for light: Light3D in kept:
		var level: float = level_of(light)
		if level > 0.0:
			light.set_meta(META_LEVEL, minf(level + fade, 1.0))
		elif fade > 0.0 and lit < slots():
			light.set_meta(META_LEVEL, minf(fade, 1.0))
			lit += 1
	energy_writes = 0
	for light: Light3D in all:
		if _apply(light):
			energy_writes += 1


## Budgeted lights shown with energy above zero, for tests and reports.
func lit_count() -> int:
	var count: int = 0
	for light: Light3D in lights():
		if shown(light) and light.light_energy > 0.0:
			count += 1
	return count


## False when `light` or a parent is hidden. Walked by hand, unlike
## `is_visible_in_tree`, so it also answers outside a tree (unit tests).
static func shown(light: Light3D) -> bool:
	var node: Node = light
	while node != null:
		if node is Node3D and not (node as Node3D).visible:
			return false
		node = node.get_parent()
	return true


## Where `light` is, from its parents' transforms when it is not in a tree.
static func where(light: Light3D) -> Vector3:
	if light.is_inside_tree():
		return light.global_position
	var at: Transform3D = light.transform
	var parent: Node = light.get_parent()
	while parent is Node3D:
		at = (parent as Node3D).transform * at
		parent = parent.get_parent()
	return at.origin


## Writes `light`'s energy when it differs, and hides it from the renderer at
## zero; true when it wrote an energy.
static func _apply(light: Light3D) -> bool:
	var energy: float = wanted_of(light) * level_of(light)
	LightBudgetDraw.set_dark(light, not energy > 0.0)
	if light.light_energy == energy:
		return false
	light.light_energy = energy
	return true


func _on_node_added(node: Node) -> void:
	# A light handed over while outside the tree had its full energy; it starts
	# dark here instead, before any frame can draw or count it.
	if node is Light3D and node.has_meta(META_WANTED):
		_apply(node as Light3D)
		LightBudgetDraw.keep(node as Light3D)  # Entering the tree showed it.
