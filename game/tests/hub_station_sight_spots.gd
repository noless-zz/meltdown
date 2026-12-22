extends RefCounted

## The eyes `test_hub_station_sight.gd` judges a station in use from (#2829;
## CRW-2, CMF-3). On presets 2 to 4 the pilot steps towards and away from a
## station's screens while he uses it, and takes it into use without a hop from
## anywhere within the walk's `use_reach_m` of its spot (`HubHop.stands_by`), so
## the edge of that reach in front of him, to his left and to his right is
## judged as well as the spot. The reach is read from `xr/base_walk.json`
## through the walk, and each edge is pulled in to where his body last stands
## on the floor walking out from the spot (`BaseWalkFloor.can_stand`): a console
## or prop keeps him short of the full reach there. The eye's height is the
## walk's (`BaseWalk.eye`), the seat's on every walking preset; no preset sets
## one of its own. Preset 1 never walks and is judged from the spot only.

const AT_SPOT: String = "at its spot"
## How finely the way out from the spot is walked, metres.
const STEP_M: float = 0.01


## Plan directions (x, z) from the way the place faces, as `BaseWalk.step`
## moves the pilot: ahead is -z at facing 0, and right is +x.
static func ways(facing_deg: float) -> Dictionary[String, Vector2]:
	var facing: float = deg_to_rad(facing_deg)
	var ahead: Vector2 = Vector2(-sin(facing), -cos(facing))
	var right: Vector2 = Vector2(-ahead.y, ahead.x)
	return {"front": ahead, "left": -right, "right": right}


## How far the pilot stands from `spot` along `way` walking out up to `reach`
## metres: the last step his body stands on the floor at.
static func edge(walk: BaseWalk, spot: Vector2, way: Vector2, reach: float) -> float:
	var steps: int = int(floor(reach / STEP_M + 0.0001))
	var out: float = 0.0
	for i: int in range(1, steps + 1):
		if not walk.floor_.can_stand(spot + way * (i * STEP_M)):
			break
		out = i * STEP_M
	return out


## The eyes, in room space, the station at `hop`'s place is judged from on
## comfort preset `number`, keyed by where they stand: the place's own eye, and
## on a walking preset the edge of its reach in front, left and right.
static func eyes(hop: HubHop, number: int) -> Dictionary[String, Vector3]:
	var found: Dictionary[String, Vector3] = {AT_SPOT: hop.eye().origin}
	if hop.walk == null or not BaseWalk.allowed(number):
		return found
	var walk: BaseWalk = hop.walk
	var place: Dictionary = hop.places.places[hop.at]
	var spot: Vector2 = place["spot"]
	var kept: Vector2 = walk.position
	var sides: Dictionary[String, Vector2] = ways(float(place["facing_deg"]))
	for side: String in sides:
		var out: float = edge(walk, spot, sides[side], walk.settings.use_reach)
		walk.position = spot + sides[side] * out
		found["%s %.2f m" % [side, out]] = walk.eye().origin
	walk.position = kept
	return found
