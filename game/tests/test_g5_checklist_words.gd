extends RefCounted

## The G5 checklist says what the game says (#3300, DEV-6, ARC-4): where a step
## names a row, a sign or a part, the words are looked up in the game's own data, so
## words changed later show here as a step to update.

const PATH: String = "res://data/checklists/g5.json"
const STATION: String = "res://data/coop/station.json"
const DOCK: String = "res://data/hub/dock.json"
const TRANSFER: String = "res://data/hub/transfer.json"
const MENU: String = "res://xr/dev_menu.json"
## Step -> [file, path of keys to the words]. What stands in braces, and all after it,
## is the game's to fill in, so only the words before it are looked for.
const QUOTES: Dictionary[String, Array] = {
	"station_reads": [[STATION, "host"], [STATION, "type_code"], [STATION, "local_title"]],
	"letter_pad": [[STATION, "type_code"], [STATION, "delete"], [STATION, "back"]],
	"lobby_ready": [[STATION, "host"], [STATION, "mark_ready"], [STATION, "mark_not_ready"], [STATION, "leave"],
		[STATION, "microphone_allowed"]],
	"local_join": [[STATION, "mark_ready"]],
	"base_visit": [[DOCK, "words/home"], [STATION, "at_home"]],
	"base_talk": [[STATION, "launch"]],
	"base_transfer": [[TRANSFER, "words/title"], [TRANSFER, "words/approve"]],
	"code_join": [[STATION, "type_code"]],
	"own_comfort": [["res://data/upgrades/wide_radar.json", "name"], ["res://data/upgrades/look_aim.json", "name"],
		["res://data/crew/roles.json", "roles/0/name"], ["res://data/crew/roles.json", "roles/2/name"]],
	"launch_together": [[STATION, "launch"], ["res://data/coop/start_wait.json", "host_text"],
		["res://data/coop/start_wait.json", "pilot_text"]],
	"wifi_cut": [["res://data/upgrades/coldfire_nozzle.json", "name"], ["res://data/coop/host_silence.json", "sign_text"]],
	"shaft_vote": [["res://xr/shaft_panel.json", "picks/lot_text"], ["res://xr/shaft_panel.json", "picks/chip_text"]],
	"leave_and_rejoin": [[STATION, "rejoin"], [MENU, "back_text"]],
	"escape_pod": [["res://view/coop_pod_look.json", "repair_text"]],
	"headset_off": [["res://data/coop/pilot_marks.json", "away"]],
	"rejoin": [["res://data/coop/pilot_marks.json", "dropped"], [STATION, "rejoin"]],
	"voice_mute": [[STATION, "mute"], [STATION, "unmute"]],
	"friendly_fire": [[STATION, "turn_friendly_fire_on"]],
	"keep_run": [["res://data/run/suspend.json", "coop/row_text"], [STATION, "launch_kept_run"], [STATION, "kept_run"]],
}


static func _text(id: String) -> String:
	var step: ChecklistStep = Checklist.load_file(PATH).step(id)
	return "" if step == null else step.do_text + " " + step.look_for


## The value at `path` in `file`, a list's place given as its number; null when there is none.
static func _at(file: String, path: String) -> Variant:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	for key: String in path.split("/"):
		if value is Array and key.is_valid_int() and int(key) < (value as Array).size():
			value = (value as Array)[int(key)]
		elif value is Dictionary:
			value = (value as Dictionary).get(key)
		else:
			return null
	return value


func test_the_steps_quote_the_games_own_words() -> String:
	for id: String in QUOTES:
		var text: String = _text(id)
		for quote: Array in QUOTES[id]:
			var shown: String = str(_at(quote[0], quote[1])).get_slice("{", 0).get_slice(":", 0).strip_edges()
			if shown == "" or shown == "<null>" or not text.contains(shown):
				return "%s does not say \"%s\" (%s, %s)" % [id, shown, quote[0], quote[1]]
	return ""


## The seconds a pilot is told to expect are the data's.
func test_the_seconds_are_the_games() -> String:
	var wait: int = roundi(float(_at("res://data/coop/team_wait.json", "wait_msec")) / 1000.0)
	for id: String in ["escape_together", "shaft_vote"]:
		if not _text(id).contains("%d seconds" % wait):
			return "%s does not say the team waits %d seconds" % [id, wait]
	var watch: int = roundi(float(_at("res://data/coop/watch.json", "after_seconds")))
	if not _text("watch_teammate").contains("After %d seconds" % watch):
		return "watch_teammate does not say that the screen comes after %d seconds" % watch
	var lost: float = float(_at("res://data/coop/host_silence.json", "lost_msec")) / 1000.0
	if lost > 10.0 or not _text("host_lost").contains("within ten seconds"):
		return "host_lost promises ten seconds, and the host is given up after %.1f" % lost
	return "" if _text("voice_heard").contains("%d m" % roundi(VoiceSpeakers.MAX_DISTANCE)) \
		else "voice_heard does not name the distance a voice carries"


## The menu's Mine page in a co-op level is what `DevMenuReturn` and the hidden rows leave.
func test_the_menus_rows_and_page_have_their_names() -> String:
	var spec: DevMenuSpec = DevMenuSpec.load_file()
	var row: String = ""
	for entry: Dictionary in spec.entries:
		if str(entry.get("kind", "")) == DevMenuSpec.KIND_RETURN:
			row = str(entry["label"])
	if row == "" or not _text("leave_and_rejoin").contains(row):
		return "leave_and_rejoin does not name the row \"%s\"" % row
	var menu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MENU))
	var pages: Dictionary[String, String] = {"leave_and_rejoin": "return", "voice_mute": "mute_2"}
	for id: String in pages:
		for section: Dictionary in menu["sections"]:
			if (section["entries"] as Array).has(pages[id]) and not _text(id).contains(str(section["label"])):
				return "%s does not name the menu's page \"%s\"" % [id, section["label"]]
	return ""


## What the old list said and the game no longer does: one escape ending the level for
## all, the first pick deciding (record 0024), no Rejoin by room code (#2963).
func test_the_list_no_longer_says_what_was_changed() -> String:
	var all: String = FileAccess.get_file_as_string(PATH)
	for gone: String in ["ends for everyone when one ship escapes", "first pick", "offers no Rejoin"]:
		if all.contains(gone):
			return "g5.json still says \"%s\"" % gone
	return "" if _text("rejoin").contains("room code") else "rejoin does not ask for a game joined by room code"
