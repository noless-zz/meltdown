extends RefCounted

## The confirm and back cues in one place on every home base station (#1663,
## part of playtest #1641, CRW-2, CRF-3, ARC-4, CMF-6): the template has one
## cue place; the Workbench, Fitting Bay, Parts Locker and Crew Quarters (the
## Logbook's station went in #2529) each show both cues in it and nowhere else, with nothing else drawn
## over it; the confirm cue names A right-handed and X left-handed (#1573's
## `ConfirmPrompt`, read through `AimHand`); and a template without a cue key
## is refused naming the key.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Lists: GDScript = preload("res://tests/test_hub_template_lists.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const CUE_KEYS: Array[String] = ["cue_left_m", "cue_right_m", "cue_top_m", "cue_bottom_m", "cue_font_size",
	"cue_confirm_text", "cue_back_text"]
## The stations the owner named, as [station id, face to switch to or ""];
## the Logbook's station went in #2529.
const PLACES: Array = [["craft", ""], ["fit", ""], ["craft", "locker"], ["crew", ""]]
const EDGE_M: float = 0.0005


## A rig holding a thumbstick mapping, so `AimHand` reads its hand mode, with
## the room and open stations under it as `HubWiring.attach` hangs them.
static func _rig_with_stations(hub: HubText, left_handed: bool) -> HubStations:
	var script: GDScript = GDScript.new()
	script.source_code = "extends Node3D\nvar mapping: ThumbstickMapping = ThumbstickMapping.new()\n"
	script.reload()
	var rig: Node3D = Node3D.new()
	rig.set_script(script)
	(rig.get("mapping") as ThumbstickMapping).left_handed = left_handed
	var room: HubRoom = HubRoom.new()
	rig.add_child(room)
	var stations: HubStations = HubStations.new(room)
	rig.add_child(stations)
	stations.open(hub)
	stations.update({})
	return stations


## Takes station `place[0]` into use, switching the Workbench to its Locker when asked.
static func _enter(stations: HubStations, hub: HubText, place: Array) -> void:
	Stations._use(stations, place[0])
	if place[1] == "locker":
		Stations._press(stations, hub, HubLocker.switch_row(hub.model, HubLocker.TREE)["action"])
	stations.advance(HubStations.SETTLE_SECONDS)


## Each visible thing on `screen` but its face (and the sheet behind it), frame and cues, as a box on the face.
static func _others(screen: HubStationScreen, cues: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for found: Node in screen.find_children("*", "VisualInstance3D", true, false):
		var each: VisualInstance3D = found as VisualInstance3D
		if not _shown(each, screen) or cues.is_ancestor_of(each) or each.name in ["Face", HubScreenFace.BACK_NAME, "Frame"] \
				or (screen.get_node("Frame") as Node).is_ancestor_of(each):
			continue
		var at: Transform3D = HubScreenMeasure.in_space_of(each, screen)
		# A label's glyphs are only built once drawn, so its box is measured from its font.
		var box: AABB = at * (_label_box(each as Label3D) if each is Label3D else each.get_aabb())
		if box.size.x > 0.0 and box.size.y > 0.0:
			out.append({"path": str(screen.get_path_to(each)), "box": Rect2(box.position.x, box.position.y, box.size.x, box.size.y)})
	return out


## The box `label`'s words take in its own space.
static func _label_box(label: Label3D) -> AABB:
	if label.text == "":
		return AABB()
	var font: Font = ThemeDB.fallback_font
	var wraps: bool = label.autowrap_mode != TextServer.AUTOWRAP_OFF and label.width > 0.0
	var size: Vector2 = font.get_multiline_string_size(label.text, label.horizontal_alignment, label.width, label.font_size) \
		if wraps else font.get_string_size(label.text, label.horizontal_alignment, -1, label.font_size)
	if wraps:
		size.x = label.width
	size *= label.pixel_size
	var top: float = 0.0 if label.vertical_alignment == VERTICAL_ALIGNMENT_TOP else size.y * 0.5
	return AABB(Vector3(-size.x * 0.5, top - size.y, 0.0), Vector3(size.x, size.y, 0.0001))


## Whether `node` and every node up to `screen` are visible; the stations are not in a scene tree here.
static func _shown(node: Node, screen: Node) -> bool:
	var each: Node = node
	while each != null and each != screen:
		if each is Node3D and not (each as Node3D).visible:
			return false
		each = each.get_parent()
	return true


func test_the_template_has_one_cue_place_off_the_card_and_picture() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var keys: Array[String] = []
	for key: String in template:
		if key.begins_with("cue_"):
			keys.append(key)
	keys.sort()
	var want: Array[String] = CUE_KEYS.duplicate()
	want.sort()
	if keys != want:
		return "the template's cue keys are %s, not %s" % [keys, want]
	var cue: Rect2 = HubStationTemplate.cue_rect(template)
	if cue.intersects(HubStationTemplate.card_rect(template)):
		return "the cue box %s lies over the card %s" % [cue, HubStationTemplate.card_rect(template)]
	# Since #1709 the cues stand on the card's add-on panel, off the picture's whole screen.
	if cue.intersects(HubStationTemplate.picture_rect(template)):
		return "the cue box %s lies over the picture %s" % [cue, HubStationTemplate.picture_rect(template)]
	if not HubStationTemplate.panel_rect(template).encloses(cue):
		return "the cue box %s leaves the card's panel %s" % [cue, HubStationTemplate.panel_rect(template)]
	return ""


func test_a_template_without_a_cue_key_or_with_a_bad_one_is_refused_naming_it() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubStationTemplate.DEFAULT_FILE))
	for key: String in CUE_KEYS:
		var missing: Dictionary = good.duplicate(true)
		missing.erase(key)
		if not str(HubStationTemplate.parse(JSON.stringify(missing)).get("error", "")).contains(key):
			return "a template without %s was accepted" % key
	var cases: Dictionary = {
		"cue_confirm_text": "Press A: select",
		"cue_bottom_m": 0.0,
		"cue_left_m": -0.1,
		"cue_right_m": 0.05,
		"cue_font_size": 28.5,
		"cue_back_text": 1,
	}
	for key: String in cases:
		var bad: Dictionary = good.duplicate(true)
		bad[key] = cases[key]
		var parsed: Dictionary = HubStationTemplate.parse(JSON.stringify(bad))
		if not str(parsed.get("error", "")).contains(key):
			return "%s = %s gave %s" % [key, cases[key], parsed]
	return ""


func test_cue_letters_and_lines_are_held_to_the_measured_limits() -> String:
	var screen: Dictionary = HubScreenLook.load_file()
	var shipped: Dictionary = HubStationTemplate.load_file()
	var hub: HubText = Bay._built_hub()
	hub.leave_station()
	var stations: HubStations = _rig_with_stations(hub, false)
	_enter(stations, hub, PLACES[0])
	var label: Node3D = stations.cues("craft").get_node(HubStationCues.CONFIRM_NAME) as Node3D
	var at: Transform3D = HubScreenMeasure.in_space_of(label, stations.get_parent())
	var distance: float = at.origin.length()
	var scale: float = at.basis.get_scale().y
	Stations._free(stations)
	var problem: String = HubStationTemplate.problem(shipped, screen, distance, scale)
	if problem != "":
		return "the shipped cues at %.3f m, %.2f×: %s" % [distance, scale, problem]
	var cases: Dictionary = {"cue_font_size": 16.0, "cue_back_text": "Stick left: back to the stations", "cue_bottom_m": 0.09}
	for key: String in cases:
		var bad: Dictionary = shipped.duplicate()
		bad[key] = cases[key]
		problem = HubStationTemplate.problem(bad, screen, distance, scale)
		if not problem.contains(key):
			return "%s = %s at %.3f m gave \"%s\"" % [key, cases[key], distance, problem]
	return ""


func test_every_station_shows_both_cues_in_the_one_place_and_nowhere_else() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var place: Rect2 = HubStationTemplate.cue_rect(template).grow(EDGE_M)
	var back: String = str(template["cue_back_text"])
	for left_handed: bool in [false, true]:
		var hand: String = AimHand.LEFT if left_handed else AimHand.RIGHT
		var confirm: String = HubStationCues.confirm_words(template, hand)
		var hub: HubText = Bay._built_hub()
		hub.leave_station()
		var stations: HubStations = _rig_with_stations(hub, left_handed)
		for each: Array in PLACES:
			_enter(stations, hub, each)
			var id: String = each[0]
			var problem: String = _cues_problem(stations, id, place, [confirm, back])
			if problem != "":
				Stations._free(stations)
				return "%s%s, %s-handed: %s" % [id, " " + each[1] if each[1] != "" else "", hand, problem]
		Stations._tap(stations, DevMenuModel.LEFT)
		for id: String in stations.ids:
			if stations.cues(id) != null and stations.cues(id).visible:
				Stations._free(stations)
				return "choosing a station, %s still shows its cues" % id
		Stations._free(stations)
	return ""


func test_the_confirm_cue_names_the_hand_modes_button() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var right: String = HubStationCues.confirm_words(template, AimHand.RIGHT)
	var left: String = HubStationCues.confirm_words(template, AimHand.LEFT)
	if not right.begins_with("A") or not left.begins_with("X") or right.contains(ConfirmPrompt.TAG):
		return "the confirm cue reads \"%s\" right-handed and \"%s\" left-handed" % [right, left]
	return ""


func test_the_cue_code_names_no_station() -> String:
	var source: String = FileAccess.get_file_as_string("res://xr/hub_station_cues.gd")
	for id: String in Stations.ORDER:
		if source.contains("\"%s\"" % id):
			return "hub_station_cues.gd names station %s" % id
	return ""


## What is wrong with the cues on station `id`, in use, or "".
static func _cues_problem(stations: HubStations, id: String, place: Rect2, words: Array) -> String:
	var cues: HubStationCues = stations.cues(id)
	if cues == null or not cues.visible:
		return "no cues show"
	if cues.words() != words:
		return "the cues read %s, not %s" % [cues.words(), words]
	for box: Rect2 in cues.boxes():
		if not place.encloses(box):
			return "a cue at %s leaves the template's place %s" % [box, place]
	var screen: HubStationScreen = stations.screen(id)
	if screen.find_children("*", "HubStationCues", true, false).size() > 1:
		return "the screen holds more than one set of cues"
	for line: String in stations.texts():
		if line in words:
			return "the rows say \"%s\" as well" % line
	for other: Dictionary in _others(screen, cues):
		if (other["box"] as Rect2).grow(-EDGE_M).intersects(place.grow(-EDGE_M * 2.0)):
			return "%s at %s is drawn over the cues' place" % [other["path"], other["box"]]
	for each: String in stations.ids:
		if each != id and stations.cues(each) != null and stations.cues(each).visible:
			return "%s shows its cues too" % each
	return ""
