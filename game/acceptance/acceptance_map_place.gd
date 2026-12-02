class_name AcceptanceMapPlace
extends RefCounted

## A step's `map_place` (#1712, MAP-1, GFX-2, DEV-6): fly the step with the
## map in that place (`MapChoice.PLACES`) and open, so its screenshots show it.
## The owner judges the dash map's size from the m6 `map_dash` step's pictures,
## one on each cockpit. The choice is set in memory only, never saved, so the
## pilot's own choice is neither read nor written; when the step ends the place
## and the map's open state the scene had before come back. View only: the
## step's pinned hash shows the simulation is untouched (ARC-3, CMF-6).
##
## In a suite: `"map_place": "cockpit"`, with a replay.

const KEY: String = "map_place"

var _place: String = ""
## The place the scene had before the step, and whether its map was open.
var _before: String = ""
var _was_open: bool = false


## Reads `map_place` from a step's JSON into `step`; "" or the problem, with
## the field named.
static func parse_step(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	if not data.has(KEY):
		return ""
	var where: String = "%s.%s" % [field, KEY]
	if typeof(data[KEY]) != TYPE_STRING or not MapChoice.PLACES.has(data[KEY]):
		return "%s: must be one of %s" % [where, MapChoice.PLACES]
	if step.replay_path == "":
		return "%s: only used with a replay, which the step does not list" % where
	step.map_place = data[KEY]
	return ""


## Puts `main`'s map in the step's place, or returns null when the step names
## none or the scene has no map.
static func apply(main: Node, step: AcceptanceStep) -> AcceptanceMapPlace:
	var hologram: MapHologram = _hologram(main)
	if step.map_place == "" or hologram == null:
		return null
	var held: AcceptanceMapPlace = AcceptanceMapPlace.new()
	held._place = step.map_place
	held._before = MapChoice.current_place
	held._was_open = hologram.visible
	held.before_tick(main)
	return held


## Before each replay frame: the place again and the map open, since a new
## session closes it (`MapWiring.update`) and the wiring follows the place.
func before_tick(main: Node) -> void:
	MapChoice.current_place = _place
	var map: MapWiring = main.get("map") as MapWiring
	if map != null and map.hologram != null:
		map.follow_choice()
		map.hologram.visible = true


## When the step ends: the place and open state from before it.
func restore(main: Node) -> void:
	MapChoice.current_place = _before
	var map: MapWiring = main.get("map") as MapWiring
	if map != null and map.hologram != null:
		map.follow_choice()
		map.hologram.visible = _was_open


static func _hologram(main: Node) -> MapHologram:
	var map: MapWiring = main.get("map") as MapWiring if main != null else null
	return map.hologram if map != null else null
