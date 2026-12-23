class_name ReplayFriendlyFireLine
extends RefCounted

## Writes and reads a replay's friendly fire line (version 32, #2932): the
## `FriendlyFire` rule a co-op level flies with, so the host and every client
## that build their sim from the header play the same game (ARC-2, MP-2).
## Called through `ReplayRulesLine`, which writes and applies the other
## run-level lines; `Replay` is at its size limit.
##
##     friendly_fire {"damage_factor":1.0}
##
## A replay without the line has the rule off, as every replay before version
## 32 did, and is written as an older version, so the text of every other
## replay, and every hash taken from it, stays as it was.

## First format version that may carry the line.
const VERSION: int = 32
const KEY: String = "friendly_fire"


## The version a replay with the rule needs at least, or 0 without.
static func format_version(replay: Replay) -> int:
	return VERSION if replay.friendly_fire != null else 0


static func lines(replay: Replay) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if replay.friendly_fire != null:
		out.append("%s %s" % [KEY, replay.friendly_fire.to_json()])
	return out


## Gives `sim` the replay's rule, if it has one. Before the first tick.
static func apply(replay: Replay, sim: Sim) -> void:
	if replay.friendly_fire != null:
		FriendlyFire.install(sim, replay.friendly_fire)


## `json_text` is everything after "friendly_fire ". Returns "" with the rule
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
	var rule: FriendlyFire = FriendlyFire.parse_json(json_text)
	if rule.error != "":
		return "%s: %s" % [KEY, rule.error]
	replay.friendly_fire = rule
	return ""
