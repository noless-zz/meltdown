class_name OpeningClearancePoints
extends RefCounted

## The slack constants and the candidate-point search of `OpeningClearance`,
## which extends this class: the points where a ship's line could cross the
## opening, and whether one of them is left free (see that class's comment).
## A file of its own so `opening_clearance.gd` stays under 260 lines as
## debris kinds are added (#2128); every name is still reached as
## `OpeningClearance.<name>`.

## Slack on squared distances (mm²), so a ship that exactly fits counts as fitting
## whatever the last bit of a square root.
const SLACK_MM2: float = 0.001
## The same for a point computed to lie on the rectangle's side, in mm.
const EDGE_SLACK_MM: float = 0.000001
## Room a ship needs to spare all round to fly past debris, in mm (#3099): the
## bot's `LevelRouteGap.LEAST_ROOM_M` (2 cm; a ship holds a line to about 1 cm) and
## the 3 mm by which that class's grid can miss the best line. So the bot finds
## a line through every opening called open.
const LEAST_ROOM_MM: int = 23


## Candidate points as flat pairs (u, v): every crossing of two lines of fixed
## u and fixed v (the rectangle's sides and the box rectangles' edges), every
## crossing of such a line with a disc's edge, and every crossing of two discs'
## edges. Godot's vectors are single precision, too coarse for squared
## millimetres, so plain 64-bit floats are used throughout.
static func _candidates(rect: PackedFloat64Array, discs: PackedFloat64Array,
		boxes: PackedFloat64Array) -> PackedFloat64Array:
	var at_u: PackedFloat64Array = [rect[0], rect[2]]
	var at_v: PackedFloat64Array = [rect[1], rect[3]]
	# A line outside the rectangle gives only points `_free` turns away, by
	# the same test, so it is left out (#1952).
	for first: int in range(0, boxes.size(), 4):
		for side: float in [boxes[first], boxes[first + 2]]:
			if side >= rect[0] - EDGE_SLACK_MM and side <= rect[2] + EDGE_SLACK_MM:
				at_u.append(side)
		for side: float in [boxes[first + 1], boxes[first + 3]]:
			if side >= rect[1] - EDGE_SLACK_MM and side <= rect[3] + EDGE_SLACK_MM:
				at_v.append(side)
	var points: PackedFloat64Array = []
	for pv: float in at_v:
		for pu: float in at_u:
			points.append_array([pu, pv])
	for first: int in range(0, discs.size(), 3):
		var cu: float = discs[first]
		var cv: float = discs[first + 1]
		var reach_squared: float = discs[first + 2]
		for side: float in at_u:
			var across: float = reach_squared - (side - cu) * (side - cu)
			if across >= 0.0:
				points.append_array([side, cv - sqrt(across), side, cv + sqrt(across)])
		for side: float in at_v:
			var across: float = reach_squared - (side - cv) * (side - cv)
			if across >= 0.0:
				points.append_array([cu - sqrt(across), side, cu + sqrt(across), side])
		for second: int in range(first + 3, discs.size(), 3):
			points.append_array(_circle_meets(discs, first, second))
	return points


## Where the edges of discs `first` and `second` meet: none, or two points (the
## same point twice when they touch).
static func _circle_meets(discs: PackedFloat64Array, first: int, second: int) -> PackedFloat64Array:
	var meets: PackedFloat64Array = []
	var du: float = discs[second] - discs[first]
	var dv: float = discs[second + 1] - discs[first + 1]
	var d_squared: float = du * du + dv * dv
	if d_squared == 0.0:
		return meets
	var distance: float = sqrt(d_squared)
	# Distance from the first centre along the centre line to the common chord.
	var along: float = (d_squared + discs[first + 2] - discs[second + 2]) / (2.0 * distance)
	var half_chord_squared: float = discs[first + 2] - along * along
	if half_chord_squared < 0.0:
		return meets
	var half_chord: float = sqrt(half_chord_squared)
	var foot_u: float = discs[first] + du / distance * along
	var foot_v: float = discs[first + 1] + dv / distance * along
	var off_u: float = -dv / distance * half_chord
	var off_v: float = du / distance * half_chord
	meets.append_array([foot_u + off_u, foot_v + off_v, foot_u - off_u, foot_v - off_v])
	return meets


static func _free(pu: float, pv: float, rect: PackedFloat64Array, discs: PackedFloat64Array,
		boxes: PackedFloat64Array) -> bool:
	if pu < rect[0] - EDGE_SLACK_MM or pu > rect[2] + EDGE_SLACK_MM \
			or pv < rect[1] - EDGE_SLACK_MM or pv > rect[3] + EDGE_SLACK_MM:
		return false
	for index: int in range(0, discs.size(), 3):
		var du: float = pu - discs[index]
		var dv: float = pv - discs[index + 1]
		if du * du + dv * dv < discs[index + 2] - SLACK_MM2:
			return false
	for index: int in range(0, boxes.size(), 4):
		if pu > boxes[index] + EDGE_SLACK_MM and pu < boxes[index + 2] - EDGE_SLACK_MM \
				and pv > boxes[index + 1] + EDGE_SLACK_MM and pv < boxes[index + 3] - EDGE_SLACK_MM:
			return false
	return true
