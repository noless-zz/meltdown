extends RefCounted

## The hangar door's three shaft cards and Random (#2546, part 6 of #2519;
## RUN-8, CRW-2, DEV-7). The owner: "a door should have like a screen ...
## which you can select, one of the three doors or maybe press random". The
## door shows the three offered shafts at once, each with its label and its
## risk and reward line; picking one by the stick and A, or by the aim, flies
## it; Random flies the shaft the run's seed takes, the same for the same seed.
## Launch and the stepping first-mine row stay as they were.

const FirstMine: GDScript = preload("res://tests/test_hub_first_mine.gd")
const LaunchAsk: GDScript = preload("res://tests/test_hub_launch_ask.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const LAUNCH: Dictionary = {"action": HubText.ACTION_LAUNCH}
const PICK: Dictionary = {"action": HubFirstMine.ACTION}


static func _door_hub(run: RunWiring) -> HubText:
	return FirstMine._hub(run)


## Selects the row doing `action` at the Launch station and presses A.
static func _press(hub: HubText, action: Dictionary) -> String:
	if not LaunchAsk._select(hub, action):
		return "the Launch station has no row %s: %s" % [action, LaunchAsk._actions(hub)]
	return hub.press()


func test_the_door_shows_three_cards_with_label_risk_and_reward_then_random() -> String:
	var run: RunWiring = FirstMine._run()
	var hub: HubText = _door_hub(run)
	var mine: Dictionary = FirstMine._mine(hub)
	var cards: Array = mine.get("cards", [])
	var offer: Array[String] = hub.model.first_mine.offer
	if cards.size() != 4:
		return "the first mine shows %d cards, not three and Random" % cards.size()
	var look: Dictionary = ShaftPanelLook.load_file()
	for i: int in 3:
		var kind: String = offer[i]
		var card: Dictionary = cards[i]
		var label: String = str(run.shafts.labels[kind])
		var line: String = ShaftPanelLook.detail_line(look, run.shafts.risks[kind], run.shafts.rewards[kind])
		var notes: Array[String] = HubDoorPanel.notes_of(card, look)
		if card["kind"] != kind or card["text"] != HubDoor.short_name(label):
			return "card %d shows %s \"%s\" for %s" % [i, card["kind"], card["text"], kind]
		if card["text"] + ": " + notes[0] != label or notes.size() != 2 or notes[1] != line:
			return "card %d reads %s, not its label and \"%s\"" % [i, notes, line]
		if card["action"] != HubDoor.fly_action(kind) or not card["selectable"]:
			return "card %d does %s" % [i, card["action"]]
	var random: Dictionary = cards[3]
	if random["id"] != HubDoor.RANDOM or random["action"] != HubDoor.fly_action(""):
		return "the last card is %s doing %s" % [random["id"], random["action"]]
	return ""


func test_no_offer_shows_no_cards_and_no_card_rows() -> String:
	var hub: HubText = LaunchAsk._station(null)
	if not HubDoor.cards(hub.model).is_empty() or FirstMine._mine(hub).has("cards"):
		return "with nothing to pick the door shows cards"
	for action: Dictionary in LaunchAsk._actions(hub):
		if action.get("action", "") == HubDoor.ACTION_FLY:
			return "with nothing to pick the station has a card row"
	return ""


func test_the_station_keeps_launch_and_the_first_mine_then_a_row_per_card() -> String:
	var run: RunWiring = FirstMine._run()
	var hub: HubText = _door_hub(run)
	var offer: Array[String] = hub.model.first_mine.offer
	var want: Array[Dictionary] = [LAUNCH, PICK]
	for kind: String in offer:
		want.append(HubDoor.fly_action(kind))
	want.append(HubDoor.fly_action(""))
	if LaunchAsk._actions(hub) != want:
		return "the Launch station does %s, not %s" % [LaunchAsk._actions(hub), want]
	return ""


func test_each_card_pressed_with_the_stick_and_a_flies_its_shaft_counted_once() -> String:
	for i: int in 3:
		var run: RunWiring = FirstMine._run()
		var hub: HubText = _door_hub(run)
		var kind: String = hub.model.first_mine.offer[i]
		var started: int = run.profile.stats.runs_started
		var reason: String = _press(hub, HubDoor.fly_action(kind))
		if reason != "" or hub.launched.is_empty():
			return "card %d did not launch: %s" % [i, reason]
		HubLaunch.start_run(run, hub.model.first_mine)
		if run.state.first_shaft() != kind or run.state.plan.run_seed != FirstMine.RUN_SEED:
			return "card %d flies %s on seed %d, not %s" % [i, run.state.first_shaft(), run.state.plan.run_seed, kind]
		if run.profile.stats.runs_started != started:
			return "card %d counted another run" % i
	return ""


func test_random_flies_the_seeds_shaft_the_same_for_the_same_seed() -> String:
	var flown: Array[String] = []
	for run_seed: int in [FirstMine.RUN_SEED, FirstMine.RUN_SEED]:
		var run: RunWiring = FirstMine._run(run_seed)
		var hub: HubText = _door_hub(run)
		var seeded: String = run.state.plan.default_first(run.shafts)
		if HubDoor.flown_by(hub.model, HubDoor.fly_action("")) != seeded:
			return "Random names %s, the seed takes %s" % [HubDoor.flown_by(hub.model, HubDoor.fly_action("")), seeded]
		var reason: String = _press(hub, HubDoor.fly_action(""))
		if reason != "" or hub.launched.is_empty():
			return "Random did not launch: %s" % reason
		if FirstMine._mine(hub)["kind"] != seeded:
			return "after Random the door names %s, not %s" % [FirstMine._mine(hub)["kind"], seeded]
		HubLaunch.start_run(run, hub.model.first_mine)
		if run.state.first_shaft() != seeded:
			return "Random flies %s, the seed's shaft is %s" % [run.state.first_shaft(), seeded]
		flown.append(run.state.first_shaft())
	if flown[0] != flown[1]:
		return "the same seed flew %s then %s" % [flown[0], flown[1]]
	return ""


func test_a_random_after_a_pick_drops_the_pick() -> String:
	var run: RunWiring = FirstMine._run()
	var hub: HubText = _door_hub(run)
	var problem: String = FirstMine._press(hub, 2)
	if problem != "":
		return problem
	if _press(hub, HubDoor.fly_action("")) != "":
		return "Random did not launch"
	HubLaunch.start_run(run, hub.model.first_mine)
	if run.state.first_shaft() != run.state.plan.default_first(run.shafts):
		return "Random after a pick flies %s" % run.state.first_shaft()
	return ""


func test_with_a_run_waiting_a_card_only_asks_then_the_confirm_flies_it() -> String:
	var run: RunWiring = FirstMine._run()
	var hub: HubText = _door_hub(run)
	hub.model.set_waiting(LaunchAsk._save())
	hub.move(0)
	var kind: String = hub.model.first_mine.offer[1]
	if _press(hub, HubDoor.fly_action(kind)) != "" or not hub.launched.is_empty() or not hub.model.launch_asking:
		return "a card with a run waiting did not only ask: asking %s" % hub.model.launch_asking
	if hub.selected() != {"action": HubText.ACTION_RESUME}:
		return "after the ask the selection is %s, not Resume" % hub.selected()
	if _press(hub, LAUNCH) != "" or hub.launched.is_empty():
		return "the confirm did not launch"
	if hub.model.first_mine.pick != kind:
		return "the confirm kept the pick %s, not %s" % [hub.model.first_mine.pick, kind]
	return ""


func test_the_door_draws_the_cards_framing_the_selected_one_inside_the_door() -> String:
	var run: RunWiring = FirstMine._run()
	var hub: HubText = Stations._hub(Profile.new())
	hub.model.shafts = run.shafts
	hub.model.first_mine = HubFirstMine.of(run.state)
	hub.model.set_waiting(LaunchAsk._save())
	var stations: HubStations = Stations._open(hub)
	var panel: HubDoorPanel = stations.door
	var room: HubRoom = stations.room()
	var result: String = ""
	Stations._use(stations, "launch")
	var kind: String = hub.model.first_mine.offer[2]
	LaunchAsk._select(hub, HubDoor.fly_action(kind))
	stations.redraw()
	var cards: HubDoorCards = panel.cards()
	if cards == null:
		result = "the door draws no cards"
	elif not cards.is_selected(HubDoor.card_id(2)) or cards.is_selected(HubDoor.card_id(0)):
		result = "the third card is not the framed one"
	elif cards.texts(HubDoor.card_id(2)) != PackedStringArray([HubDoor.short_name(str(run.shafts.labels[kind])),
			ShaftPanelLook.detail_line(ShaftPanelLook.load_file(), run.shafts.risks[kind], run.shafts.rewards[kind])]):
		# The shaft panel card's name and lines, nothing else (#2566).
		result = "the third card reads %s" % [cards.texts(HubDoor.card_id(2))]
	elif cards.card(HubDoor.RANDOM) == null:
		result = "the door draws no Random card"
	else:
		result = panel.problem(room, _eye(room))
	Stations._free(stations)
	return result


func test_the_aim_on_a_card_selects_its_row_and_a_flies_it() -> String:
	var run: RunWiring = FirstMine._run()
	var hub: HubText = Stations._hub(Profile.new())
	hub.model.shafts = run.shafts
	hub.model.first_mine = HubFirstMine.of(run.state)
	var stations: HubStations = Stations._open(hub)
	var panel: HubDoorPanel = stations.door
	var room: HubRoom = stations.room()
	var result: String = ""
	Stations._use(stations, "launch")
	stations.redraw()
	var cards: HubDoorCards = panel.cards()
	var kind: String = hub.model.first_mine.offer[1]
	if cards == null:
		result = "the door draws no cards"
	else:
		var eye: Vector3 = _eye(room) + Vector3.UP * 1.2
		var at: Vector3 = HubScreenMeasure.in_space_of(cards.card(HubDoor.card_id(1)), room).origin
		if panel.card_at(room, eye, at - eye) != HubDoor.card_id(1):
			result = "the ray on the second card finds \"%s\"" % panel.card_at(room, eye, at - eye)
		elif panel.card_at(room, eye, eye - at) != "":
			result = "a ray away from the door finds a card"
		else:
			stations.point(eye, at - eye)
			if hub.selected() != HubDoor.fly_action(kind):
				result = "the aim on the second card selects %s" % hub.selected()
			elif hub.press() != "" or hub.launched.is_empty() or hub.model.first_mine.pick != kind:
				result = "A after the aim did not fly %s: pick %s" % [kind, hub.model.first_mine.pick]
	Stations._free(stations)
	return result


static func _eye(room: HubRoom) -> Vector3:
	var places: HubPlaces = HubPlaces.load_for(room.spec)
	var spot: Vector2 = places.places[places.index_of("launch")]["spot"]
	return Vector3(spot.x, 0.0, spot.y)
