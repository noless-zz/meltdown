class_name RobotPlan
extends RobotPlanRead

## The robots a generated level gets (#378, GEN-1, CMB-3, ARC-4), read from
## `data/gen/robots.json`:
##
##     {"types": ["drone", "glider"], "min_per_level": 4, "max_per_level": 8,
##      "max_per_module": 2, "min_start_distance": 20, "min_reactor_distance": 8,
##      "near_start_distance": 40, "max_near_start": 2}
##
## `types` names robot files in `data/robots/`, each once. A level gets from
## `min_per_level` to `max_per_level` robots, at most `max_per_module` in any
## one module. Distances are metres from the level's start and from the
## reactor's centre, held as whole millimetres so placement is exact (ARC-2).
## The caller hands over the file's text and the robot files' text by id,
## because `gen/` never opens files; the robot files give each type's radius,
## which sets how much room a robot needs.
##
## `max_near_start` caps how many robots stand within `near_start_distance` of
## the start (#531, GEN-3), so a short level cannot open on an ambush; the
## owner tunes how busy the start is here, without code (ARC-4).
##
## A run's shaft can ask for a busier or quieter level with a robot scale
## (#991, RUN-1, GEN-2): `scaled(robot_scale, placements)` is a copy whose
## count range is `round(min_per_level * robot_scale)` to
## `round(max_per_level * robot_scale)`. The top is capped at `max_per_module`
## robots in every module but the start's, yet the cap never takes it below
## `max_per_level`, and the bottom never rises above the top; so a scale of
## 1.0 or more never gives a range below the file's, and 1.0 gives exactly the
## file's range and the same levels. The scale is a number from 0 to
## `MAX_ROBOT_SCALE`; anything else is an error on the copy.
##
## A level for a team is scaled further, and must never have fewer robots than
## the same level with one ship less (#3159, COOP-1). `scaled` is told the
## scale one ship would have, and `count_for` then stretches that ship's draw
## over the team's wider range: a level with few robots for one ship has few,
## but never fewer, for a team.
##
## A type may wait for depth (#1540, CRF-7, CRW-3): the optional key
## `first_level` maps a type id to the first run depth it is placed at, e.g.
## `"first_level": {"warden": 2}`; a type it leaves out is placed from depth 1.
## `types` and `radii_mm` hold only the types of the plan's `depth`, in file
## order, and a parsed plan is depth 1. So every caller that knows nothing of
## depth (`--seed`, the validator sweep, a run's first level) draws from the
## same list as before a deeper type was added, and those levels stay exactly
## as they were; `for_depth` gives the plan a deeper run level is built with.
## At least one type must be placed from depth 1.

## Largest robot scale `scaled` accepts.
const MAX_ROBOT_SCALE: float = 10.0
## Largest number `RandomNumberGenerator.randi` gives.
const MAX_DRAW: int = 0xFFFFFFFF

## How many counts one ship's range has in this level, or 0 when this plan's own
## range is that range.
var one_ship_counts: int = 0


## Parses the plan's text. `robot_texts` maps a robot id to its data file's
## text; a type missing from it, or whose file is rejected, is named.
static func parse_json(text: String, robot_texts: Dictionary) -> RobotPlan:
	var plan: RobotPlan = RobotPlan.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		plan.error = "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		return plan
	if typeof(json.data) != TYPE_DICTIONARY:
		plan.error = "top level must be a JSON object"
		return plan
	plan.error = plan._read(json.data, robot_texts)
	if plan.error != "":
		plan._clear_types()
	else:
		plan._take_depth(1)
	return plan


## Each type's radius in millimetres by id, as `LevelValidator.validate` takes
## them for a generated level's unresolved robots. Every type of the file, so
## one validator serves a level of any depth.
func radii_by_id() -> Dictionary[String, int]:
	var radii: Dictionary[String, int] = {}
	for index: int in all_types.size():
		radii[all_types[index]] = all_radii_mm[index]
	return radii


## The first run depth each type of the file is placed at, by id.
func first_level_by_id() -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for index: int in all_types.size():
		found[all_types[index]] = first_levels[index]
	return found


## This plan for a run level of depth `p_depth` (1 is a run's first level):
## a copy whose `types` are those placed from that depth or shallower. A depth
## below 1 is read as 1.
func for_depth(p_depth: int) -> RobotPlan:
	var copy: RobotPlan = _copy()
	if copy.error == "":
		copy._take_depth(maxi(p_depth, 1))
	return copy


## This plan with its robot count range scaled by `robot_scale` for a level of
## `placements` modules, as the class comment says. A bad scale gives a copy
## with `error` set and no types. `one_ship_scale` is the scale the same level
## has for one ship; left out, the plan is for one ship.
func scaled(robot_scale: float = 1.0, placements: int = 0,
		one_ship_scale: float = robot_scale) -> RobotPlan:
	var copy: RobotPlan = _copy()
	if not is_finite(robot_scale) or robot_scale < 0.0 or robot_scale > MAX_ROBOT_SCALE:
		copy.error = "robot_scale must be a number from 0 to %s" % MAX_ROBOT_SCALE
	if copy.error != "":
		copy._clear_types()
		return copy
	var range_: Vector2i = count_range(robot_scale, placements)
	copy.min_per_level = range_.x
	copy.max_per_level = range_.y
	var one_ship: Vector2i = count_range(one_ship_scale, placements)
	copy.one_ship_counts = one_ship.y - one_ship.x + 1
	return copy


## The scaled robot count range, lowest in `x` and highest in `y`, for a valid
## `robot_scale` and a level of `placements` modules (0 when unknown: no cap).
func count_range(robot_scale: float, placements: int = 0) -> Vector2i:
	var high: int = roundi(max_per_level * robot_scale)
	if placements > 0:
		# Every module but the start's holds at most `max_per_module`.
		var room: int = max_per_module * maxi(placements - 1, 0)
		high = mini(high, maxi(room, max_per_level))
	var low: int = mini(roundi(min_per_level * robot_scale), high)
	return Vector2i(low, high)


## The robots a level wants for `draw`, a number from 0 to `MAX_DRAW`. For one
## ship it is the lowest count plus `draw` modulo the size of the range, as it
## always was, so those levels stay as they are. A team's range is split evenly
## over the same order of draws, so every count in it can come up and a range
## whose ends are no lower never gives a lower count for the same draw. In whole
## numbers, so every device agrees (ARC-2).
func count_for(draw: int) -> int:
	var counts: int = max_per_level - min_per_level + 1
	var drawn_from: int = one_ship_counts if one_ship_counts > 0 else counts
	# The remainder is one ship's count; the quotient orders the draws within it.
	var draws_each: int = MAX_DRAW / drawn_from + 1
	var place: int = (draw % drawn_from) * draws_each + draw / drawn_from
	return min_per_level + place * counts / (drawn_from * draws_each)


## Everything but the count range, which `scaled` sets and `for_depth` keeps.
func _copy() -> RobotPlan:
	var copy: RobotPlan = RobotPlan.new()
	copy.types = types.duplicate()
	copy.radii_mm = radii_mm.duplicate()
	copy.depth = depth
	copy.all_types = all_types.duplicate()
	copy.all_radii_mm = all_radii_mm.duplicate()
	copy.first_levels = first_levels.duplicate()
	copy.min_per_level = min_per_level
	copy.max_per_level = max_per_level
	copy.one_ship_counts = one_ship_counts
	copy.max_per_module = max_per_module
	copy.min_start_distance_mm = min_start_distance_mm
	copy.min_reactor_distance_mm = min_reactor_distance_mm
	copy.near_start_distance_mm = near_start_distance_mm
	copy.max_near_start = max_near_start
	copy.error = error
	return copy


func _clear_types() -> void:
	types.clear()
	radii_mm.clear()
	all_types.clear()
	all_radii_mm.clear()
	first_levels.clear()


func _take_depth(p_depth: int) -> void:
	depth = p_depth
	types.clear()
	radii_mm.clear()
	for index: int in all_types.size():
		if first_levels[index] <= p_depth:
			types.append(all_types[index])
			radii_mm.append(all_radii_mm[index])
