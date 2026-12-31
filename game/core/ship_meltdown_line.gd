class_name ShipMeltdownLine
extends RefCounted

## The seconds a pilot's own crew would add to the meltdown, in the text their
## fitted ship travels as (#3251, CRW-1, RUN-5): in co-op the countdown is one for
## the whole team, so every headset needs every pilot's seconds to work out the
## same one (MP-2, ARC-2). Written last, only when there are some, as
##
##   meltdown_seconds <seconds>
##
## The team gets the most that any one launched pilot brings, never the sum
## (`give_team`): nobody is worse off than alone, and four crews do not add up to a
## meltdown without danger (CRW-3). What the team gets goes on the replay's crew line
## (`ReplayCrewLine`), so a replay file never has this line on a ship.

const PREFIX: String = "meltdown_seconds "


static func text(seconds: int) -> String:
	return "%s%d" % [PREFIX, seconds]


## `line` is the whole line. Keeps the seconds as the crew of `scratch`, the one ship
## `ReplayShipLines.read_ship` reads. `cap` is the most a whole crew may give, from the
## roles file, which core does not open. Returns "" or the problem.
static func parse(scratch: Replay, line: String, seen: Dictionary[String, bool], cap: int) -> String:
	if seen.has("meltdown_seconds"):
		return "'meltdown_seconds' appears twice"
	seen["meltdown_seconds"] = true
	var number: String = line.substr(PREFIX.length())
	if not number.is_valid_int():
		return "meltdown_seconds needs a whole number of seconds"
	var seconds: int = number.to_int()
	if seconds < 1 or seconds > CrewBonus.MELTDOWN_SECONDS_MAX:
		return "meltdown_seconds must be 1 to %d, found %d" % [CrewBonus.MELTDOWN_SECONDS_MAX, seconds]
	if seconds > cap:
		return "%d extra seconds of meltdown are more than the %d a crew may give" % [seconds, cap]
	scratch.crew = CrewBonus.of(0, seconds)
	return ""


## Lengthens the team's countdown in `replay` to what `scratch`'s crew gives, when
## that is more than any ship read before it gave.
static func give_team(replay: Replay, scratch: Replay) -> void:
	if scratch.crew == null:
		return
	var team: CrewBonus = replay.crew if replay.crew != null else CrewBonus.new()
	replay.crew = CrewBonus.of(team.hold_slots, maxi(team.meltdown_seconds, scratch.crew.meltdown_seconds))
