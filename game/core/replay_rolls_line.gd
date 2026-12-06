class_name ReplayRollsLine
extends RefCounted

## Writes and reads a replay's rolls line (version 28, #1918): the
## `PrimaryRolls` table a run level rolls its dropped primaries from, so a
## replay of the level rolls the same (ARC-2). Called through
## `ReplayRulesLine`, which writes and applies the other run-level lines;
## `Replay` is at its size limit.
##
##     rolls {"modifier_counts":[4,3,2,1],"modifiers":[...]}
##
## A replay without the line rolls nothing, as every replay before version 28
## did, and is written as an older version, so the text of every other
## replay, and every hash taken from it, stays as it was.

## First format version that may carry the line.
const VERSION: int = 28


## The version a replay with a rolls table needs at least, or 0 without.
static func format_version(replay: Replay) -> int:
	return VERSION if replay.primary_rolls != null else 0


static func lines(replay: Replay) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if replay.primary_rolls != null:
		out.append("rolls " + replay.primary_rolls.to_json())
	return out


## Gives `sim` the replay's rolls table, if it has one. Before the first tick.
static func apply(replay: Replay, sim: Sim) -> void:
	if replay.primary_rolls != null:
		sim.set_primary_rolls(replay.primary_rolls)


## `json_text` is everything after "rolls ". Returns "" with the table stored
## on `replay`, or a problem without the line number.
static func parse(replay: Replay, json_text: String,
		seen: Dictionary[String, bool], version: int) -> String:
	if seen.is_empty():
		return "the first line must be '%s <version>'" % Replay.FORMAT_NAME
	if version < VERSION:
		return "a rolls line needs format version %d or later" % VERSION
	if seen.has("rolls"):
		return "'rolls' appears twice"
	seen["rolls"] = true
	var table: PrimaryRolls = PrimaryRolls.parse_json(json_text)
	if table.error != "":
		return "rolls: " + table.error
	replay.primary_rolls = table
	return ""
