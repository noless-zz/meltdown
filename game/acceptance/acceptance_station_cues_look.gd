class_name AcceptanceStationCuesLook
extends RefCounted

## The confirm and back cues' part of the home base look checks (#1663, CRW-2,
## CRF-3, ARC-4, DEV-1): `workbench_look`, `fitting_look`, `locker_look` and
## `crew_look` each ask it once their station is in use. In right-handed and
## then left-handed mode (the rig's mapping, as the dev menu's hand switch sets
## it) the station shows both cues, the confirm cue naming A and then X, each
## inside the template's one cue place, and no other station shows any. The
## hand mode is put back as it was found.
##
## Since #1709 the cues and the card stand on an add-on panel under the
## screen (`HubCardPanel`): it must show with the cues, hold the template's
## card and cue boxes, and keep off the picture, which has the whole screen.


## What is wrong with the cues on station `id` in use under `main`, or "";
## the words read in each hand mode go into `measurements["cues"]`.
static func problem(main: Node, stations: HubStations, id: String, measurements: Dictionary) -> String:
	var mapping: ThumbstickMapping = main.get("mapping") as ThumbstickMapping
	if mapping == null:
		return "the scene has no thumbstick mapping to switch hands with"
	var was: bool = mapping.left_handed
	var template: Dictionary = HubStationTemplate.load_file()
	var read: Dictionary = {}
	var found: String = ""
	for left: bool in [false, true]:
		mapping.left_handed = left
		stations.redraw()
		var hand: String = AimHand.LEFT if left else AimHand.RIGHT
		var cues: HubStationCues = stations.cues(id)
		read[hand] = cues.words() if cues != null else []
		if found == "":
			found = _hand_problem(stations, id, template, hand)
	mapping.left_handed = was
	stations.redraw()
	measurements["cues"] = read
	return found


static func _hand_problem(stations: HubStations, id: String, template: Dictionary, hand: String) -> String:
	var cues: HubStationCues = stations.cues(id)
	if cues == null or not cues.visible:
		return "%s shows no confirm and back cues %s-handed" % [id, hand]
	var want: Array[String] = [HubStationCues.confirm_words(template, hand), str(template["cue_back_text"])]
	if cues.words() != want:
		return "%s's cues read %s %s-handed, not %s" % [id, cues.words(), hand, want]
	var place: Rect2 = HubStationTemplate.cue_rect(template).grow(0.0005)
	for box: Rect2 in cues.boxes():
		if not place.encloses(box):
			return "%s's cue at %s leaves the template's cue place %s" % [id, box, place]
	var panel: String = panel_problem(cues, id, template)
	if panel != "":
		return panel
	for other: String in stations.ids:
		if other != id and stations.cues(other) != null and stations.cues(other).visible:
			return "%s shows its cues while %s is in use" % [other, id]
	return ""


## What is wrong with the card's add-on panel on station `id`'s `cues`, or "".
static func panel_problem(cues: HubStationCues, id: String, template: Dictionary) -> String:
	var panel: HubCardPanel = HubCardPanel.of(cues)
	if panel == null or not panel.is_visible_in_tree():
		return "%s shows no add-on panel under its screen for the card and cues" % id
	if not panel.rect.encloses(HubStationTemplate.card_rect(template)) \
			or not panel.rect.encloses(HubStationTemplate.cue_rect(template)):
		return "%s's add-on panel %s does not hold the card and the cues" % [id, panel.rect]
	if panel.rect.intersects(HubStationTemplate.picture_rect(template)):
		return "%s's add-on panel %s lies over the picture" % [id, panel.rect]
	return ""
