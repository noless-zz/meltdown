class_name SeedSource
extends RefCounted

## Writes and reads the source string of a generated level (#1011, #1540):
##
##     seed:<n>[:depth=<d>][:ships=<c>][:robots=<scale>]
##
## The source names the level, so the same source always builds the same level
## (ARC-2, GEN-2). `depth` is the run depth the level is built for (`RunPlan.depth`,
## 1 for a run's first level): deeper levels may place robot types the first
## level never sees (`RobotPlan.for_depth`, CRF-7). `ships` is how many ships a
## co-op team launched with, who meet more robots (`CoopScaling`, COOP-1, #3019).
## `robots` is the chosen shaft's robot count scale (RUN-1), without the team's.
## A depth of 1, one ship and a scale of 1.0 are never written, so every level
## flown alone and every run's first level keep the source `seed:<n>` they always
## had. Kept apart from `LevelSwitch`, which is near its size limit and hands
## these on under its old names.

const PREFIX: String = "seed:"
const DEPTH_SUFFIX: String = ":depth="
const SHIPS_SUFFIX: String = ":ships="
const ROBOTS_SUFFIX: String = ":robots="
## Longest seed accepted: 18 digits always fit a 64-bit int.
const SEED_MAX_DIGITS: int = 18


static func write(level_seed: int, robot_scale: float = 1.0, depth: int = 1,
		ship_count: int = 1) -> String:
	var source: String = PREFIX + str(level_seed)
	if depth > 1:
		source += DEPTH_SUFFIX + str(depth)
	if ship_count > 1:
		source += SHIPS_SUFFIX + str(ship_count)
	return source if robot_scale == 1.0 else source + ROBOTS_SUFFIX + str(robot_scale)


## `source`'s level for a team of `ship_count` ships; a source that names no
## level is returned as it is, so it is still refused where it is read.
static func for_ships(source: String, ship_count: int) -> String:
	if seed_of(source) < 0 or robot_scale_of(source) <= 0.0 or depth_of(source) < 1:
		return source
	return write(seed_of(source), robot_scale_of(source), depth_of(source), ship_count)


## The seed a `seed:` source names, or -1 when it is not one.
static func seed_of(source: String) -> int:
	if not source.begins_with(PREFIX):
		return -1
	var rest: String = source.substr(PREFIX.length())
	var cut: int = rest.find(":")
	return number_from(rest if cut < 0 else rest.substr(0, cut))


## The robot count scale a `seed:` source names: 1.0 when it names none, -1.0
## when its scale is not a number above 0, so a bad source is never flown.
static func robot_scale_of(source: String) -> float:
	var cut: int = source.find(ROBOTS_SUFFIX)
	if cut < 0:
		return 1.0
	var text: String = source.substr(cut + ROBOTS_SUFFIX.length())
	if not text.is_valid_float() or text.to_float() <= 0.0 or not is_finite(text.to_float()):
		return -1.0
	return text.to_float()


## The run depth a `seed:` source names: 1 when it names none, -1 when its
## depth is not a whole number from 1 to `RunPlan.MOST_LEVELS`.
static func depth_of(source: String) -> int:
	return _whole(source, DEPTH_SUFFIX, RunPlan.MOST_LEVELS)


## The ships a `seed:` source is built for: 1 when it names none, -1 when its
## count is not a whole number from 1 to `CoopScaling.MAX_SHIPS`.
static func ships_of(source: String) -> int:
	return _whole(source, SHIPS_SUFFIX, CoopScaling.MAX_SHIPS)


## The whole number after `suffix` in `source`: 1 without one, -1 outside 1 to `most`.
static func _whole(source: String, suffix: String, most: int) -> int:
	var cut: int = source.find(suffix)
	if cut < 0:
		return 1
	var text: String = source.substr(cut + suffix.length())
	var end: int = text.find(":")
	var number: int = number_from(text if end < 0 else text.substr(0, end))
	return number if number >= 1 and number <= most else -1


## `text` as a whole number, or -1 unless it is only digits (at most `SEED_MAX_DIGITS`).
static func number_from(text: String) -> int:
	if text == "" or text.length() > SEED_MAX_DIGITS:
		return -1
	for character: String in text:
		if not "0123456789".contains(character):
			return -1
	return text.to_int()
