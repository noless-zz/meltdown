extends RefCounted

## The hangar door's wall takes the presses itself (#2752, part 1 of 2; CRW-2,
## RUN-1, RUN-8, PLT-5): the aim on Resume, Launch, each shaft card and Random
## selects it and A or the trigger does what the Launch station's row does, for
## either hand, with and without a run waiting; the stick reaches those and
## nothing else, in the order drawn; a second A under a still aim never scraps
## a waiting run; every word fits its card and reads from the Launch place; and
## a refusal is said on the wall.

const FirstMine: GDScript = preload("res://tests/test_hub_first_mine.gd")
const LaunchAsk: GDScript = preload("res://tests/test_hub_launch_ask.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const FRAME_S: float = 1.0 / 60.0
## Frames the smoothed aim is given to settle.
const AIM_FRAMES: int = 30
const CARD_IDS: Array[String] = ["shaft_0", "shaft_1", "shaft_2", "random"]
const RESUME: Dictionary = {"action": HubText.ACTION_RESUME}
const LAUNCH: Dictionary = {"action": HubText.ACTION_LAUNCH}
const ASK: Dictionary = {"action": HubText.ACTION_LAUNCH_ASK}


## A hub text on the shipped shafts, offering `offer` (the run's own when empty).
static func _hub(waiting: bool, offer: Array[String] = []) -> HubText:
	var run: RunWiring = FirstMine._run()
	var hub: HubText = Stations._hub(Profile.new())
	hub.model.shafts = run.shafts
	hub.model.first_mine = HubFirstMine.of(run.state)
	if not offer.is_empty():
		hub.model.first_mine.offer = offer
	if waiting:
		hub.model.set_waiting(LaunchAsk._save())
	return hub


## The choices the wall must offer and their actions, in the order drawn.
static func _wanted(hub: HubText, waiting: bool) -> Dictionary[String, Dictionary]:
	var out: Dictionary[String, Dictionary] = {}
	if waiting:
		out[HubDoor.RESUME] = RESUME
	out[HubDoor.LAUNCH] = ASK if waiting else LAUNCH
	for i: int in 3:
		out[CARD_IDS[i]] = HubDoor.fly_action(hub.model.first_mine.offer[i])
	out[HubDoor.RANDOM] = HubDoor.fly_action("")
	return out


## The eye at the Launch place, in room space.
static func _eye(room: HubRoom) -> Vector3:
	var places: HubPlaces = HubPlaces.load_for(room.spec)
	var spot: Vector2 = places.places[places.index_of("launch")]["spot"]
	return Vector3(spot.x, 0.0, spot.y)


## The base through `HubWiring` at the Launch station, in the hand mode.
static func _wiring(hub_text: HubText, left_handed: bool) -> HubWiring:
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = left_handed
	rig.set("mapping", mapping)
	var hub: HubWiring = HubWiring.new()
	hub.panel = HubPanel.new()
	hub.text = hub_text
	hub.stations = Stations._open(hub.text)
	hub.room = hub.stations.get_parent() as HubRoom
	hub.aiming.rig = rig
	Stations._use(hub.stations, "launch")
	_frame(hub, "")
	return hub


static func _close(hub: HubWiring) -> void:
	Stations._free(hub.stations)
	hub.panel.free()
	hub.aiming.rig.free()


## One frame as `main.gd` runs it, with `button` ("" for none) held.
static func _frame(hub: HubWiring, button: String) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {button: true} if button != "" else {}
	hub.read(values)
	hub.stations.advance(FRAME_S)
	hub.update(false, Transform3D.IDENTITY, FRAME_S)


## Points the aiming hand, held low beside the Launch place, at choice `id`.
static func _aim(hub: HubWiring, id: String) -> void:
	var side: float = -0.2 if hub.aiming.hand() == AimHand.LEFT else 0.2
	var hand_at: Vector3 = _eye(hub.room) + Vector3(-side, -0.4, 0.2)  # Facing the door, right is towards -x.
	var along: Vector3 = HubDoorAim.place(hub.stations.door, hub.room, id) - hand_at
	AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), Transform3D(Basis.looking_at(along), hand_at))
	for i: int in AIM_FRAMES:
		_frame(hub, "")


func test_the_aim_and_a_or_the_trigger_press_every_choice_with_either_hand() -> String:
	for left_handed: bool in [false, true]:
		var hand: String = AimHand.LEFT if left_handed else AimHand.RIGHT
		for waiting: bool in [false, true]:
			for id: String in _wanted(_hub(waiting), waiting):
				for button: String in [AimHand.confirm_button(hand), AimHand.trigger_button(hand)]:
					var problem: String = _press_by_aim(left_handed, waiting, id, button)
					if problem != "":
						return "%s hand, run waiting %s, %s with %s: %s" % [hand, waiting, id, button, problem]
	return ""


static func _press_by_aim(left_handed: bool, waiting: bool, id: String, button: String) -> String:
	var text: HubText = _hub(waiting)
	var want: Dictionary = _wanted(text, waiting)[id]
	var hub: HubWiring = _wiring(text, left_handed)
	var problem: String = ""
	_aim(hub, id)
	if text.selected() != want or HubDoorAim.action_of(hub.stations.door, id) != want:
		problem = "the aim selects %s, the door draws %s, not %s" % [text.selected(),
			HubDoorAim.action_of(hub.stations.door, id), want]
	elif not (HubDoorAim.node_of(hub.stations.door, id).get_node(HubDoorPanel.EDGE) as Node3D).visible:
		problem = "the choice is not framed"
	elif not LaunchAsk._actions(text).has(want):
		problem = "no row of the Launch station does %s" % want
	elif want == RESUME:
		if text.press() != "" or text.resumed.is_empty():  # The wiring would need a saved run on disk.
			problem = "A did not resume"
	else:
		_frame(hub, button)
		if waiting and (not text.model.launch_asking or hub.launching.is_launching()):
			problem = "the first press did not only ask"
		elif not waiting and not hub.launching.is_launching():
			problem = "the press started no launch"
		elif want.has("shaft") and text.model.first_mine.pick != want["shaft"]:
			problem = "picked \"%s\"" % text.model.first_mine.pick
	_close(hub)
	return problem


func test_the_heading_the_gaps_and_the_far_side_are_no_choice() -> String:
	var stations: HubStations = Stations._open(_hub(true))
	Stations._use(stations, "launch")
	var door: HubDoorPanel = stations.door
	var room: HubRoom = stations.room()
	var eye: Vector3 = _eye(room)
	var result: String = ""
	var mine: Rect2 = HubDoorAim.rect_of(door, HubDoor.FIRST_MINE)
	var to_room: Transform3D = HubScreenMeasure.in_space_of(door, room)
	var spots: Dictionary[String, Vector2] = {
		"the heading": Vector2(0.0, mine.end.y - 0.05),
		"the gap over it": Vector2(0.0, mine.end.y + 0.02),
		"beside the door": Vector2(2.0, 0.0),
	}
	for spot: String in spots:
		var at: Vector3 = to_room * Vector3(spots[spot].x, spots[spot].y, 0.0)
		if HubDoorAim.choice_at(door, room, eye, at - eye) != "":
			result = "%s is %s" % [spot, HubDoorAim.choice_at(door, room, eye, at - eye)]
	var away: Vector3 = eye - HubDoorAim.place(door, room, HubDoor.LAUNCH)
	if result == "" and HubDoorAim.choice_at(door, room, eye, away) != "":
		result = "an aim away from the door finds a choice"
	if result == "" and HubDoorAim.choice_at(null, room, eye, away) != "":
		result = "no door still has a choice"
	Stations._free(stations)
	return result


func test_the_stick_steps_through_every_choice_in_the_order_drawn_and_nothing_else() -> String:
	for waiting: bool in [false, true]:
		var hub: HubText = _hub(waiting)
		var stations: HubStations = Stations._open(hub)
		Stations._use(stations, "launch")
		var seen: Array[Dictionary] = [hub.selected()]
		for i: int in 20:
			var line: int = hub.selected_line()
			Stations._tap(stations, DevMenuModel.DOWN)
			if hub.selected_line() == line:
				break
			seen.append(hub.selected())
		var drawn: Array[String] = HubDoorAim.choices(stations.door)
		var want: Dictionary[String, Dictionary] = _wanted(hub, waiting)
		Stations._free(stations)
		if drawn != want.keys():
			return "run waiting %s: the door draws %s" % [waiting, drawn]
		if seen != want.values():
			return "run waiting %s: the stick reaches %s" % [waiting, seen]
	return ""


## The wall must not move under a still aim when it asks: a card sliding under
## the ray would take the selection from Resume, and the next A scrap the run.
func test_a_second_press_under_a_still_aim_never_scraps_the_waiting_run() -> String:
	for id: String in [HubDoor.LAUNCH] + CARD_IDS:
		var text: HubText = _hub(true, ["hot", "sump", "chute"] as Array[String])
		var hub: HubWiring = _wiring(text, false)
		_aim(hub, id)
		var before: Rect2 = HubDoorAim.rect_of(hub.stations.door, id)
		_frame(hub, AimHand.confirm_button(AimHand.RIGHT))
		for i: int in AIM_FRAMES:
			_frame(hub, "")
		var after: Rect2 = HubDoorAim.rect_of(hub.stations.door, id)
		var asking: bool = text.model.launch_asking
		var selected: Dictionary = text.selected()
		_close(hub)
		if not asking or selected != RESUME:
			return "after A on %s the door asks %s with %s selected" % [id, asking, selected]
		if not before.is_equal_approx(after):
			return "asking moved %s from %s to %s" % [id, before, after]
	return ""


func test_every_word_fits_its_card_and_reads_for_every_offer() -> String:
	var kinds: Array[String] = FirstMine._shafts().kinds
	for kind: String in kinds:
		var offer: Array[String] = [kind]
		for other: String in kinds:
			if other != kind and offer.size() < 3:
				offer.append(other)
		for asking: bool in [false, true]:
			for waiting: bool in [asking, true]:
				var hub: HubText = _hub(waiting, offer)
				var stations: HubStations = Stations._open(hub)
				Stations._use(stations, "launch")
				if asking:
					LaunchAsk._select(hub, HubDoor.fly_action(kind))
					hub.press()
				stations.redraw()
				var problem: String = stations.door.problem(stations.room(), _eye(stations.room()))
				if problem == "":
					problem = _wrapped_name(stations.door)
				Stations._free(stations)
				if problem != "":
					return "offering %s, run waiting %s, asking %s: %s" % [offer, waiting, asking, problem]
	return ""


## A card's name or the heading that does not stay on one line, or "".
static func _wrapped_name(door: HubDoorPanel) -> String:
	for id: String in CARD_IDS + ([HubDoor.FIRST_MINE] as Array[String]):
		var title: Label3D = HubDoorAim.node_of(door, id).get_node(HubDoorPanel.TITLE) as Label3D
		if ShaftPanelWords.width_m(title, title.text) > title.width * title.pixel_size:
			return "\"%s\" does not stay on one line" % title.text
	return ""


func test_the_check_refuses_words_past_their_card() -> String:
	var hub: HubText = _hub(false)
	var kind: String = hub.model.first_mine.offer[0]
	hub.model.shafts.labels[kind] = "Unpronounceablylongshaft: usual robots"
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, "launch")
	stations.redraw()
	var problem: String = stations.door.problem(stations.room(), _eye(stations.room()))
	Stations._free(stations)
	return "" if problem.contains("wider than its plate") else "a name too long for its card gives \"%s\"" % problem


func test_a_refused_press_says_why_on_the_wall_until_the_next_input() -> String:
	for waiting: bool in [false, true]:
		for id: String in [HubDoor.LAUNCH, "shaft_1"]:
			var hub: HubText = _hub(waiting)
			hub.model.fitting.primary[0] = "arc_lance"  # Not crafted: the fitting check refuses it.
			var reason: String = hub.model.launch_check()
			var stations: HubStations = Stations._open(hub)
			Stations._use(stations, "launch")
			Stations._press(stations, hub, _wanted(hub, waiting)[id])
			var note: Label3D = stations.door.button(HubDoor.LAUNCH).get_node(HubDoorPanel.NOTE) as Label3D
			var said: String = note.text if note.visible else ""
			var problem: String = stations.door.problem(stations.room(), _eye(stations.room()))
			Stations._tap(stations, DevMenuModel.UP)
			var later: String = note.text if note.visible else ""
			Stations._free(stations)
			if reason == "" or said != reason:
				return "run waiting %s: a refused %s says \"%s\", not \"%s\"" % [waiting, id, said, reason]
			if problem != "":
				return "a refusal on the wall: %s" % problem
			if later == reason:
				return "the refusal stays on the wall after the stick moved"
	return ""
