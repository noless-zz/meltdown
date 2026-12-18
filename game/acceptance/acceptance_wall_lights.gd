class_name AcceptanceWallLights
extends RefCounted

## What the `wall_lights` check samples while its step flies (#2634, GFX-4,
## PRF-2, PRF-8, DEV-6): after every flown tick, how many lights the level's
## dearest wall piece pays for (`LightReach`), and which budgeted lights the
## renderer still works out at zero energy. `lights_in_view` counts the lights
## that shine; a wall pays for every one that is drawn, dark or not.
##
## A light in another world (a panel's own viewport) lights no wall and is left
## out. Out of a scene tree (the unit tests' runner) the light budget never
## runs, so nothing is sampled. It only reads the scene; the simulation's hashes stand (MP-2).

const CHECK: String = "wall_lights"
## The most lights one wall piece may pay for (GFX-4).
const MOST: int = 8

## Why the scene could not be sampled, or "".
var problem: String = ""
## The dearest piece's lights on each flown tick, in order.
var counts: PackedInt32Array = PackedInt32Array()
## Budgeted lights found drawn at zero energy, "path", first seen first.
var dark_lights: Array[String] = []


static func for_step(step: AcceptanceStep) -> AcceptanceWallLights:
	return AcceptanceWallLights.new() if step.has_check(CHECK) else null


## Samples the scene after a flown tick.
func sample_main(main: Node) -> void:
	if problem != "" or not main.is_inside_tree():
		return
	var view: LevelView = main.get_node_or_null(LevelView.NODE_NAME) as LevelView
	if view == null:
		problem = "the scene draws no level"
		return
	add_sample(view, main.get_tree().root)


## Counts `view`'s wall pieces under every light below `root`.
func add_sample(view: LevelView, root: Node) -> void:
	var lights: Array[Light3D] = []
	for node: Node in root.find_children("*", "Light3D", true, false):
		var light: Light3D = node as Light3D
		if not AcceptanceLightsSampler.shown_in_view_world(light, root) or not LightBudgetDraw.drawn(light):
			continue
		lights.append(light)
		if light.is_in_group(LightBudget.LIGHTS_GROUP) and not light.light_energy > 0.0:
			var path: String = str(root.get_path_to(light))
			if not dark_lights.has(path):
				dark_lights.append(path)
	var most_here: int = 0
	for count: int in LightReach.lights_per_piece(view, lights):
		most_here = maxi(most_here, count)
	counts.append(most_here)


## The most lights a piece paid for on one tick, or 0 before any sample.
func most() -> int:
	var found: int = 0
	for count: int in counts:
		found = maxi(found, count)
	return found


func mean() -> float:
	var total: int = 0
	for count: int in counts:
		total += count
	return float(total) / float(maxi(counts.size(), 1))
