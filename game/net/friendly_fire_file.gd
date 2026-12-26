class_name FriendlyFireFile
extends RefCounted

## Turns friendly fire on for a co-op level (#2744, MP-1, CMB-1): reads
## `RULE_FILE` and writes the rule into the level's header, so the host and
## every client that build their sim from it play the same game (MP-2, ARC-2).
## Core opens no files, so the file is read here, as `CoopPodFile` reads the pods'.
##
## Unlike the pods, a rejected file refuses the level: the team chose friendly
## fire, and flying without it would be another game than the one they launched.

const RULE_FILE: String = "res://data/coop/friendly_fire.json"


## Writes the rule in `rule_file` into `replay`. Returns "" or why not,
## changing nothing then.
static func add_to(replay: Replay, rule_file: String = RULE_FILE) -> String:
	var text: String = FileAccess.get_file_as_string(rule_file)
	if text == "":
		return "%s: file not found or empty" % rule_file
	var rule: FriendlyFire = FriendlyFire.parse_json(text)
	if rule.error != "":
		return "%s: %s" % [rule_file, rule.error]
	replay.friendly_fire = rule
	return ""
