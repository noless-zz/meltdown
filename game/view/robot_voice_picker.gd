class_name RobotVoicePicker
extends RefCounted

## Chooses which robots are heard this tick and how (#1363, AUD-2, PRF-1).
## Every live robot whose type has a voice and which is within its range is a
## candidate; the nearest `max_voices` sound, ties to the lower index, so a
## full room does not overload the Quest.
##
## A wall between robot and pilot is read from the level boxes, not from a ray:
## every box is convex, so a box holding both points holds the line between
## them and nothing stands in the way. When no box holds both, the voice is
## muffled. That can call a robot round a shallow corner muffled when part of
## it might be seen, which errs towards the "hear it before you see it" the
## requirement asks for.
##
## Pure: it reads copies and writes nothing (ARC-1, MP-2).


## Mixes built since the program started; read by tests only.
static var mixes_made: int = 0


## The voices for `robots` (session copies, in the simulation's order) heard at
## `listener` in `walls`, nearest first. A null `walls` muffles nothing.
static func pick(table: RobotVoiceTable, robots: Array[RobotState], listener: Vector3,
		walls: BoxUnion) -> Array[RobotVoiceMix]:
	# Only the voices that sound are built (#2237): a full room has many robots
	# in range and few voices, and a mix per robot every frame was waste.
	var in_range: Array[int] = []
	var distances: Array[float] = []
	for index: int in robots.size():
		var robot: RobotState = robots[index]
		if robot == null or robot.def == null or robot.hull <= 0.0:
			continue
		var row: RobotVoiceRow = table.voice(robot.def.id)
		if row == null:
			continue
		var distance: float = robot.position.distance_to(listener)
		if distance > row.range_m:
			continue
		in_range.append(index)
		distances.append(distance)
	var chosen: Array[RobotVoiceMix] = []
	if in_range.is_empty():
		return chosen
	var around: Array[BoxBounds] = boxes_holding(walls, listener)
	var taken: Array[bool] = []
	taken.resize(in_range.size())
	taken.fill(false)
	for _voice: int in mini(table.max_voices, in_range.size()):
		# Nearest not yet taken; `in_range` runs in index order, so a strict
		# `<` gives a tie to the lower index, as the sort did.
		var best: int = -1
		for candidate: int in in_range.size():
			if not taken[candidate] and (best < 0 or distances[candidate] < distances[best]):
				best = candidate
		taken[best] = true
		var robot: RobotState = robots[in_range[best]]
		chosen.append(_mix(table, table.voice(robot.def.id), robot, in_range[best], distances[best],
			walls != null and not _shares_box(around, robot.position)))
	return chosen


## Whether a wall may stand between `a` and `b` in `walls`: no box holds both.
static func muffled(walls: BoxUnion, a: Vector3, b: Vector3) -> bool:
	if walls == null:
		return false
	return not _shares_box(boxes_holding(walls, a), b)


## The boxes of `walls` holding `point`.
static func boxes_holding(walls: BoxUnion, point: Vector3) -> Array[BoxBounds]:
	var holding: Array[BoxBounds] = []
	if walls == null:
		return holding
	for box: BoxBounds in walls.boxes:
		if box.holds(point, 0.0):
			holding.append(box)
	return holding


## The inverse-distance fall-off in dB at `distance` past `reference_m`: 0
## within it, -6 dB for each doubling beyond.
static func falloff_db(distance: float, reference_m: float) -> float:
	return -20.0 * log(maxf(distance, reference_m) / reference_m) / log(10.0)


static func _shares_box(boxes: Array[BoxBounds], point: Vector3) -> bool:
	for box: BoxBounds in boxes:
		if box.holds(point, 0.0):
			return true
	return false


static func _mix(table: RobotVoiceTable, row: RobotVoiceRow, robot: RobotState, index: int,
		distance: float, is_muffled: bool) -> RobotVoiceMix:
	mixes_made += 1
	var mix: RobotVoiceMix = RobotVoiceMix.new()
	mix.robot_index = index
	mix.type_id = row.id
	mix.sound = row.sound
	mix.position = robot.position
	mix.distance = distance
	mix.muffled = is_muffled
	mix.player_db = row.volume_db + (row.muffle_db if is_muffled else 0.0)
	mix.heard_db = mix.player_db + falloff_db(distance, table.reference_m)
	mix.pitch = row.pitch_for(robot.velocity.length(), robot.def.max_speed)
	return mix
