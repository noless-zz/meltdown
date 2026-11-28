class_name HubStationAim
extends RefCounted

## Which of a set of named points an aim ray picks (#1299, CRW-2, PLT-5):
## the home base's stations, and the shaft panel's entries. Split from
## `HubStations` (#1537) to keep that file short.


## The station (or any named point) whose point the ray passes nearest, within `radius` and in
## front of `origin`; "" when none does.
static func pick(origin: Vector3, direction: Vector3, points: Dictionary[String, Vector3], radius: float) -> String:
	if direction.length() < 0.001:
		return ""
	var along: Vector3 = direction.normalized()
	var best: String = ""
	var best_miss: float = radius
	for id: String in points:
		var to_point: Vector3 = points[id] - origin
		var ahead: float = to_point.dot(along)
		var miss: float = (to_point - along * ahead).length()
		if ahead > 0.0 and miss <= best_miss:
			best = id
			best_miss = miss
	return best
