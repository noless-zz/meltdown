extends RefCounted

## Lists the view and xr code that takes ship 0 for the local ship (#2697,
## MP-1, MP-2). Ship 0 is the local ship only in solo play and for a co-op
## host, so each such line makes a joiner feel, see or hear the host's events
## instead of their own. The lines found today wait on #2698; a new one fails
## here, and so does a listed one that is gone, so the fix updates the list.

## The layers that decide what the local pilot sees, hears and feels: the
## scene scripts at the project root, `view/` and `xr/`. The simulation,
## generator, network, acceptance and test code number ships on purpose.
const ROOTS: Array[String] = ["res://", "res://view", "res://xr"]
const PATTERNS: Array[String] = [
	"\\.ship\\s*[=!]=\\s*0\\b",  # An event or record tested against ship 0.
	"feed\\([^)]*,\\s*0\\s*,",  # A cue fed with ship 0 as its ship.
	"FELT_SHIP: int = 0",  # The ship `TickFeel` feeds.
]
## "file: line" for each line found today, with the issue that fixes it.
const KNOWN: Dictionary[String, int] = {
	"res://combat_hit_cues.gd: for side: String in flash.feed(events, 0, ship.orientation, ship.shield, ship.hull):": 2698,
	"res://combat_hit_cues.gd: if event.ship == 0 and event.kind == SimEvent.Kind.SHIP_HIT:": 2698,
	"res://combat_hit_cues.gd: if event.ship == 0 and event.kind == SimEvent.Kind.SALVAGE_COLLECTED:": 2698,
	"res://combat_hit_cues.gd: if event.ship == 0 and event.kind == SimEvent.Kind.WALL_IMPACT \\": 2698,
	"res://tick_feel.gd: const FELT_SHIP: int = 0": 2698,
	"res://view/miner_leave.gd: start(event.vector, event.ship == 0)": 2698,
	"res://view/component_view.gd: if event.ship == 0 and event.kind == SimEvent.Kind.COMPONENT_COLLECTED:": 2698,
}


## "file: line" for every line of the scripts under ROOTS (each root's own
## files only for "res://") that matches a pattern.
static func found() -> Array[String]:
	var regexes: Array[RegEx] = []
	for pattern: String in PATTERNS:
		regexes.append(RegEx.create_from_string(pattern))
	var sites: Array[String] = []
	for root: String in ROOTS:
		for path: String in _scripts(root, root != "res://"):
			sites.append_array(matches(path, FileAccess.get_file_as_string(path), regexes))
	return sites


## The lines of `text` (the script at `path`) that match one of `regexes`,
## as "path: stripped line". Comment lines are skipped.
static func matches(path: String, text: String, regexes: Array[RegEx]) -> Array[String]:
	var sites: Array[String] = []
	for line: String in text.split("\n"):
		var stripped: String = line.strip_edges()
		if stripped.begins_with("#"):
			continue
		for regex: RegEx in regexes:
			if regex.search(stripped) != null:
				sites.append("%s: %s" % [path, stripped])
				break
	return sites


static func _scripts(dir_path: String, deep: bool) -> Array[String]:
	var scripts: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return scripts
	for file: String in dir.get_files():
		if file.ends_with(".gd"):
			scripts.append(dir_path.path_join(file))
	if deep:
		for sub_dir: String in dir.get_directories():
			scripts.append_array(_scripts(dir_path.path_join(sub_dir), true))
	return scripts


func test_ship_zero_as_local_is_only_where_listed() -> String:
	var sites: Array[String] = found()
	var wrong: Array[String] = []
	for site: String in sites:
		if not KNOWN.has(site):
			wrong.append("new line takes ship 0 for the local ship: %s" % site)
	for site: String in KNOWN:
		if not sites.has(site):
			wrong.append("listed line is gone, take it off the #%d list: %s" % [KNOWN[site], site])
	return "; ".join(wrong)


func test_the_patterns_find_ship_zero_and_skip_the_own_ship() -> String:
	var regexes: Array[RegEx] = []
	for pattern: String in PATTERNS:
		regexes.append(RegEx.create_from_string(pattern))
	var text: String = "\n".join([
		"if event.ship == 0:",
		"\tshake.feed(events, 0, basis)",
		"if event.ship == own_ship:",
		"\tshake.feed(events, own_ship, basis)",
		"# event.ship == 0 in a comment",
		"if event.ship == 10:",
	])
	var sites: Array[String] = matches("res://a.gd", text, regexes)
	if sites != ["res://a.gd: if event.ship == 0:", "res://a.gd: shake.feed(events, 0, basis)"]:
		return "expected the two ship-0 lines, got %s" % [sites]
	return ""
