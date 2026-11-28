class_name ConsoleRowPlaces
extends RefCounted

## Where each of the floating status panel's rows went once the panel stopped
## drawing in flight (#1462, ARC-4): `res://xr/console_row_places.json` names,
## for every row of `StatusPanelRowList.NODES`, at least one place:
##   "console": what on the console carries it, each a `CockpitInstrument`
##              gauge or a `CockpitReadout` kind every cockpit file declares;
##   "cue": one of `CUES`, a screen or cue that already shows it;
##   "dev_menu": "info", the menu's Info section (`DevMenuInfo`).
## The tests hold the file to the cockpit files, so a row cannot quietly lose
## its place when a cockpit changes.

const PATH: String = "res://xr/console_row_places.json"
const CONSOLE: String = "console"
const CUE: String = "cue"
const DEV_MENU: String = "dev_menu"
const PLACES: Array[String] = [CONSOLE, CUE, DEV_MENU]
## The meltdown cue (`MeltdownCue`) and the escape and destroyed screens with
## their lists (`EscapeScreen`, `DestroyedScreen`, `EndScreenLists`).
const CUES: Array[String] = ["meltdown_cue", "end_screens"]
const DEV_MENU_SECTIONS: Array[String] = ["info"]


## The file's `rows` as {row: {place: value}}, or a message naming what is
## wrong. Every panel row must be there, and nothing else.
static func parse(text: String) -> Variant:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY or not (json.data as Dictionary).has("rows") \
			or typeof(json.data["rows"]) != TYPE_DICTIONARY:
		return "the file must be an object with a \"rows\" object"
	var rows: Dictionary = json.data["rows"]
	for row: Variant in rows:
		if not StatusPanelRowList.NODES.has(row):
			return "row \"%s\" is not a status panel row" % str(row)
		var problem: String = _place_problem(rows[row])
		if problem != "":
			return "row \"%s\": %s" % [row, problem]
	for row: String in StatusPanelRowList.names():
		if not rows.has(row):
			return "row \"%s\" has no place" % row
	return rows


static func load_file(path: String = PATH) -> Variant:
	return parse(FileAccess.get_file_as_string(path))


## What `spec`'s console is missing for `rows`, or "".
static func console_problem(rows: Dictionary, spec: CockpitSpec) -> String:
	var declared: Array[String] = []
	for instrument: CockpitInstrument in spec.instruments:
		declared.append(instrument.gauge)
	for readout: CockpitReadout in spec.readouts:
		declared.append(readout.shows)
	for row: String in rows:
		for shown: Variant in (rows[row] as Dictionary).get(CONSOLE, []):
			if not declared.has(shown):
				return "row \"%s\" goes to the console's %s, which the cockpit does not declare" % [row, shown]
	return ""


static func _place_problem(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		return "must name at least one place"
	var places: Dictionary = value
	for place: Variant in places:
		if not PLACES.has(place):
			return "unknown place \"%s\"" % str(place)
	if places.has(CONSOLE):
		if typeof(places[CONSOLE]) != TYPE_ARRAY or (places[CONSOLE] as Array).is_empty():
			return "\"console\" must be a non-empty list"
		for shown: Variant in places[CONSOLE]:
			if not (ShipGauges.NAMES.has(shown) or CockpitReadout.SHOWS.has(shown)):
				return "the console shows no \"%s\"" % str(shown)
	if places.has(CUE) and not CUES.has(places[CUE]):
		return "cue \"%s\" is not one of %s" % [str(places[CUE]), ", ".join(CUES)]
	if places.has(DEV_MENU) and not DEV_MENU_SECTIONS.has(places[DEV_MENU]):
		return "dev menu section \"%s\" is not one of %s" % [str(places[DEV_MENU]), ", ".join(DEV_MENU_SECTIONS)]
	return ""
