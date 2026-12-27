class_name ReplayHoldFireLine
extends RefCounted

## Writes and reads a replay's hold fire line (version 34, #3098): the
## `HoldFire` rule a run's level flies with, so its replay, the host and every
## client that build their sim from the header fly the same level (ARC-2, MP-2).
## Called through `ReplayRulesLine`, which writes and applies the other
## run-level lines; `Replay` is at its size limit.
##
##     hold_fire {"seconds":3.0}
##
## A replay without the line has the rule off, as every replay before version
## 34 did, and is written as an older version, so the text of every other
## replay, and every hash taken from it, stays as it was.

## First format version that may carry the line.
const VERSION: int = 34
const KEY: String = "hold_fire"


## The version a replay with the rule needs at least, or 0 without.
static func format_version(replay: Replay) -> int:
	return VERSION if replay.hold_fire != null else 0


static func lines(replay: Replay) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if replay.hold_fire != null:
		out.append("%s %s" % [KEY, replay.hold_fire.to_json()])
	return out


## Gives `sim` the replay's rule, if it has one. Before the first tick.
static func apply(replay: Replay, sim: Sim) -> void:
	if replay.hold_fire != null:
		HoldFire.install(sim, replay.hold_fire)


## `json_text` is everything after "hold_fire ". Returns "" with the rule
## stored on `replay`, or a problem without the line number.
static func parse(replay: Replay, json_text: String,
		seen: Dictionary[String, bool], version: int) -> String:
	if seen.is_empty():
		return "the first line must be '%s <version>'" % Replay.FORMAT_NAME
	if version < VERSION:
		return "a %s line needs format version %d or later" % [KEY, VERSION]
	if seen.has(KEY):
		return "'%s' appears twice" % KEY
	seen[KEY] = true
	var rule: HoldFire = HoldFire.parse_json(json_text)
	if rule.error != "":
		return "%s: %s" % [KEY, rule.error]
	replay.hold_fire = rule
	return ""
