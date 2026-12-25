class_name DevMenuSpecMine
extends RefCounted

## The dev menu's Mine section in `res://xr/dev_menu.json` (#1301, #2034,
## split from `DevMenuSpec`): each entry kind's built-in label and each text's
## built-in value. A new mine entry adds them here. Each text is optional.
##
## The `level` entry names its choices `tunnel_text`, `seed_text` (`{seed}`
## names the seed) and `random_text` (#790).
## The `return` entry (#1246) shows only while a run's level flies; once pressed
## it reads `confirm_return_text` until a second press abandons the run. In a
## co-op level (#3001) a joiner's reads `confirm_leave_team_text` and the host's
## `confirm_end_game_text`.
## The `flight_test` entry (#839) runs the first-launch flight test again.
## `level`, `restart` and `flight_test` are hidden in a co-op level (#3002).

const LABELS: Dictionary[String, String] = {
	"level": "Level",
	"restart": "Restart level",
	"flight_test": "Flight test",
	"return": "Return to base",
}
const TEXTS: Dictionary[String, String] = {
	"tunnel_text": "Test tunnel",
	"seed_text": "Seed {seed}",
	"random_text": "Random seed",
	"confirm_return_text": "Confirm: abandon run",
	"confirm_leave_team_text": "Confirm: leave the team",
	"confirm_end_game_text": "Confirm: end game for all",
}
