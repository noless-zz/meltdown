extends RefCounted

## The hangar exit door's buttons (#1775, part 8 of #1757; RUN-8, CRW-2, RUN-7,
## ARC-3): Launch, Resume while a run waits (then the main one and the first)
## and the first mine, read only, named with the shafts offered under it.
## Launch while a run waits keeps #1547's ask-once wording. The panel hangs on
## the `hangar_door` prop facing the room, frames the button selected at a
## door station and reads at #1359's least angle from the door's spot.

const LaunchAsk: GDScript = preload("res://tests/test_hub_launch_ask.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const RESUME: Dictionary = {"action": HubText.ACTION_RESUME}
const LAUNCH: Dictionary = {"action": HubText.ACTION_LAUNCH}
const ASK: Dictionary = {"action": HubText.ACTION_LAUNCH_ASK}


static func _shafts() -> ShaftOffer:
	return ShaftOffer.build(FileAccess.get_file_as_string(RunWiring.SHAFTS_FILE))


## A hub text at the Launch station with `save` waiting (null for none) and the shipped shafts.
static func _hub(save: RunSave) -> HubText:
	var hub: HubText = LaunchAsk._station(save)
	hub.model.shafts = _shafts()
	return hub


static func _ids(buttons: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for button: Dictionary in buttons:
		out.append(str(button["id"]))
	return out


static func _by_id(buttons: Array[Dictionary], id: String) -> Dictionary:
	for button: Dictionary in buttons:
		if button["id"] == id:
			return button
	return {}


static func _door_eye(room: HubRoom) -> Vector3:
	var places: HubPlaces = HubPlaces.load_for(room.spec)
	var spot: Vector2 = places.places[places.index_of("launch")]["spot"]
	return Vector3(spot.x, 0.0, spot.y)


func test_with_no_run_waiting_launch_is_the_main_button_and_resume_is_absent() -> String:
	var buttons: Array[Dictionary] = _hub(null).door()
	if _ids(buttons) != [HubDoor.LAUNCH, HubDoor.FIRST_MINE]:
		return "the door shows %s" % [_ids(buttons)]
	var launch: Dictionary = _by_id(buttons, HubDoor.LAUNCH)
	if not launch["main"] or launch["action"] != LAUNCH or not launch["selectable"]:
		return "Launch is %s" % launch
	if launch["text"] != LaunchAsk._words().row("launch_row") or not (launch["notes"] as Array).is_empty():
		return "Launch reads %s %s" % [launch["text"], launch["notes"]]
	if not launch["selected"]:
		return "Launch is not selected at the Launch station"
	return ""


func test_with_a_run_waiting_resume_is_first_main_and_selected_and_launch_only_asks() -> String:
	var hub: HubText = _hub(LaunchAsk._save())
	var buttons: Array[Dictionary] = hub.door()
	if _ids(buttons) != [HubDoor.RESUME, HubDoor.LAUNCH, HubDoor.FIRST_MINE]:
		return "the door shows %s" % [_ids(buttons)]
	var resume: Dictionary = buttons[0]
	var launch: Dictionary = buttons[1]
	var waiting: Dictionary = hub.model.waiting()
	if not resume["main"] or launch["main"] or resume["action"] != RESUME or not resume["selected"]:
		return "Resume is %s, Launch %s" % [resume, launch]
	if resume["text"] != LaunchAsk._words().row("resume_row", waiting) \
			or resume["notes"] != [LaunchAsk._words().row("resume_note", waiting)]:
		return "Resume reads %s %s" % [resume["text"], resume["notes"]]
	if launch["action"] != ASK or launch["selected"]:
		return "Launch with a run waiting does %s, selected %s" % [launch["action"], launch["selected"]]
	return ""


func test_launch_asks_once_on_the_door_and_then_confirms() -> String:
	var hub: HubText = _hub(LaunchAsk._save())
	if not LaunchAsk._select(hub, ASK) or hub.press() != "":
		return "no Launch row asked at the Launch station"
	var words: HubWords = LaunchAsk._words()
	var launch: Dictionary = _by_id(hub.door(), HubDoor.LAUNCH)
	var asked: Array = [words.row("launch_ask_row", hub.model.waiting()), words.row("launch_lost_row", hub.model.waiting())]
	if launch["action"] != LAUNCH or launch["text"] != words.row("launch_confirm_row") or launch["notes"] != asked:
		return "after asking Launch is %s" % launch
	if _ids(hub.door()) != [HubDoor.RESUME, HubDoor.LAUNCH, HubDoor.FIRST_MINE]:
		return "asking changed the buttons: %s" % [_ids(hub.door())]
	if not LaunchAsk._select(hub, LAUNCH) or not _by_id(hub.door(), HubDoor.LAUNCH)["selected"]:
		return "the confirm row is not Launch's button selected"
	return ""


func test_the_first_mine_is_read_only_and_names_the_shafts_from_the_shaft_file() -> String:
	for save: RunSave in [null, LaunchAsk._save()]:
		var hub: HubText = _hub(save)
		var mine: Dictionary = _by_id(hub.door(), HubDoor.FIRST_MINE)
		if mine["selectable"] or mine["selected"] or mine["main"] or not (mine["action"] as Dictionary).is_empty():
			return "the first mine is not read only: %s" % mine
		var notes: Array = mine["notes"]
		var shafts: ShaftOffer = _shafts()
		if mine["text"] != LaunchAsk._words().row("first_mine_row") or notes.size() != 1:
			return "the first mine reads %s %s" % [mine["text"], notes]
		for kind: String in shafts.kinds:
			var name: String = HubDoor.short_name(str(shafts.labels[kind]))
			if name == "" or name.contains(":") or not str(notes[0]).contains(name):
				return "the first mine's note %s does not name shaft %s" % [notes[0], kind]
	var none: HubText = LaunchAsk._station(null)
	if not (_by_id(none.door(), HubDoor.FIRST_MINE)["notes"] as Array).is_empty():
		return "with no shaft file the first mine still names shafts"
	return ""


func test_pressing_resume_at_the_door_resumes_and_launch_with_no_run_launches() -> String:
	var waiting: HubText = _hub(LaunchAsk._save())
	if not LaunchAsk._select(waiting, RESUME) or waiting.press() != "" or waiting.resumed != {"resume": true}:
		return "Resume at the door did not resume"
	var fresh: HubText = _hub(null)
	if not LaunchAsk._select(fresh, LAUNCH) or fresh.press() != "" or fresh.launched.is_empty():
		return "Launch at the door did not launch: %s" % fresh.launched
	return ""


func test_away_from_the_door_no_button_is_selected() -> String:
	var hub: HubText = _hub(LaunchAsk._save())
	hub.choose_station("fit")
	for button: Dictionary in hub.door():
		if button["selected"]:
			return "%s is selected at the Fitting Bay" % button["id"]
	return ""


func test_the_panel_hangs_on_the_door_facing_the_room_and_reads_from_the_door() -> String:
	var hub: HubText = Stations._hub(Profile.new())
	hub.model.set_waiting(LaunchAsk._save())
	hub.model.shafts = _shafts()
	var stations: HubStations = Stations._open(hub)
	var panel: HubDoorPanel = stations.door
	var room: HubRoom = stations.room()
	var result: String = ""
	if panel == null:
		result = "the stations drew no door panel"
	elif panel.get_parent() != room.get_node_or_null("Prop_%s" % HubDoorPanel.PROP):
		result = "the panel hangs on %s" % panel.get_parent()
	elif panel.ids() != [HubDoor.RESUME, HubDoor.LAUNCH, HubDoor.FIRST_MINE]:
		result = "the panel draws %s" % [panel.ids()]
	else:
		var at: Transform3D = HubScreenMeasure.in_space_of(panel, room)
		if at.basis.z.normalized().dot(_door_eye(room) - at.origin) <= 0.0:
			result = "the panel turns away from the door's spot"
		else:
			result = panel.problem(room, _door_eye(room))
	Stations._free(stations)
	return result


func test_the_panel_frames_the_button_selected_at_the_launch_station_only() -> String:
	var hub: HubText = Stations._hub(Profile.new())
	hub.model.set_waiting(LaunchAsk._save())
	var stations: HubStations = Stations._open(hub)
	var panel: HubDoorPanel = stations.door
	var result: String = ""
	if panel.is_selected(HubDoor.RESUME) or panel.is_selected(HubDoor.LAUNCH):
		result = "a button is framed while choosing a station"
	Stations._use(stations, "launch")
	if result == "" and (not panel.is_selected(HubDoor.RESUME) or panel.is_selected(HubDoor.LAUNCH)):
		result = "at the Launch station Resume is not the framed button"
	Stations._tap(stations, DevMenuModel.DOWN)
	if result == "" and (panel.is_selected(HubDoor.RESUME) or not panel.is_selected(HubDoor.LAUNCH)):
		result = "a step down did not frame Launch: %s" % hub.selected()
	var main_plate: Color = ((panel.button(HubDoor.RESUME).get_node(HubDoorPanel.PLATE) as MeshInstance3D)
		.material_override as StandardMaterial3D).albedo_color
	if result == "" and not main_plate.is_equal_approx(HubDoorPanel.load_look()["main_color"]):
		result = "Resume, the main button, is %s" % main_plate
	Stations._free(stations)
	return result
