class_name AcceptanceFarLights
extends RefCounted

## Point lights that touch a room's wall mesh but light none of the wall in
## view, for the `headlight_far_lights` check (#2755, LGT-1, GFX-4, DEV-6).
##
## The renderer pairs a light with every mesh its range box touches, and a level
## draws each room's walls as one mesh, so a bolt light, a flare or a muzzle
## flash anywhere in a room is paired with every wall of it. On the simulator the
## headlight once drew darker on a wall paired with two or more such lights (the
## #2621 run), whatever their energy or range. These lights recreate that: each
## sits inside the wall's own box, so it is paired with the box's wall mesh,
## behind the eye and further from the judged wall than its own range.
##
## The lights are made in the renderer only (`make`), in the level's scenario,
## and freed by `free_all`; no node is added, so nothing in the scene tree or
## the session changes (ARC-1, MP-2).

## Offsets of the first lights from the middle of their group, as (along, up)
## shares of `spread_m`; a fifth light and on go round again further out.
const PATTERN: Array[Vector2] = [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]
## Kept between a light's reach and the box's other walls, in metres.
const CLEARANCE_M: float = 0.2


## Where `count` lights go for `wall` (as `pick_wall` gives it) seen from
## `away_m` in front of it: `behind_m` further back than the eye, as far as the
## box allows, spread `spread_m` along and up. In the level's space.
static func places(wall: Dictionary, away_m: float, count: int, behind_m: float, spread_m: float,
		range_m: float) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var depth: float = float(wall["depth"])
	var back: float = clampf(away_m + behind_m, 0.0, depth - range_m - CLEARANCE_M)
	var middle: Vector3 = wall["centre"] + wall["normal"] * back
	var half_width: float = maxf(float(wall["width"]) * 0.5 - range_m - CLEARANCE_M, 0.0)
	var half_height: float = maxf(float(wall["height"]) * 0.5 - range_m - CLEARANCE_M, 0.0)
	for index: int in count:
		var offset: Vector2 = PATTERN[index % PATTERN.size()] * spread_m * float(1 + index / PATTERN.size())
		var along: float = clampf(offset.x, -half_width, half_width)
		var up: float = clampf(offset.y, -half_height, half_height)
		found.append(middle + wall["along"] * along + Vector3.UP * up)
	return found


## Whether a light at `place` with `range_m` reaches `wall`'s plane.
static func reaches(wall: Dictionary, place: Vector3, range_m: float) -> bool:
	return (place - (wall["centre"] as Vector3)).dot(wall["normal"]) <= range_m


## Whether a light at `place` with `range_m` lies whole inside `box`, so its
## range box touches that box's wall mesh and no other room's.
static func inside(box: BoxBounds, place: Vector3, range_m: float) -> bool:
	var reach: Vector3 = Vector3.ONE * range_m
	var low: Vector3 = place - reach
	var high: Vector3 = place + reach
	return low.x >= box.min_corner.x and low.y >= box.min_corner.y and low.z >= box.min_corner.z \
			and high.x <= box.max_corner.x and high.y <= box.max_corner.y and high.z <= box.max_corner.z


## Why `places` do not fit the test (a light reaches the wall or leaves its
## box), or "" when they do.
static func misplaced(wall: Dictionary, box: BoxBounds, places_found: Array[Vector3], range_m: float) -> String:
	for index: int in places_found.size():
		var place: Vector3 = places_found[index]
		if reaches(wall, place, range_m):
			return "light %d at %s reaches the judged wall" % [index, place]
		if not inside(box, place, range_m):
			return "light %d at %s is not inside the wall's box" % [index, place]
	return ""


## Shadowless point lights at `places` (global), made in `scenario` only.
## Returns the renderer ids to hand to `free_all`.
static func make(scenario: RID, places_found: Array[Vector3], range_m: float, energy: float,
		color: Color) -> Array[RID]:
	var made: Array[RID] = []
	for place: Vector3 in places_found:
		var light: RID = RenderingServer.omni_light_create()
		RenderingServer.light_set_color(light, color)
		RenderingServer.light_set_param(light, RenderingServer.LIGHT_PARAM_ENERGY, energy)
		RenderingServer.light_set_param(light, RenderingServer.LIGHT_PARAM_RANGE, range_m)
		RenderingServer.light_set_shadow(light, false)
		var instance: RID = RenderingServer.instance_create2(light, scenario)
		RenderingServer.instance_set_transform(instance, Transform3D(Basis.IDENTITY, place))
		made.append(instance)
		made.append(light)
	return made


## Frees what `make` made, instances first.
static func free_all(made: Array[RID]) -> void:
	for rid: RID in made:
		if rid.is_valid():
			RenderingServer.free_rid(rid)
	made.clear()


## [passed, worst change, words] for the judged wall's mean brightness with
## each count of lights (`means`, count to mean): every mean within
## `max_change` of the mean with the fewest lights, as a share of it.
static func verdict(means: Dictionary, max_change: float, min_mean: float) -> Array:
	var counts: Array = means.keys()
	counts.sort()
	if counts.is_empty():
		return [false, 0.0, "nothing was drawn"]
	var reference: float = float(means[counts[0]])
	var words: PackedStringArray = []
	for count: Variant in counts:
		words.append("%d: %.4f" % [int(count), float(means[count])])
	var text: String = ", ".join(words)
	if reference < min_mean:
		return [false, 0.0, "the headlight leaves the wall at %.4f, under %.4f, with %d lights (%s)" % [
			reference, min_mean, int(counts[0]), text]]
	var worst: float = 0.0
	for count: Variant in counts:
		worst = maxf(worst, absf(float(means[count]) - reference) / reference)
	return [worst <= max_change, snappedf(worst, 0.0001), "%s; most %.1f%% from %d lights (max %.1f%%)" % [
		text, worst * 100.0, int(counts[0]), max_change * 100.0]]
