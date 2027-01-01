extends RefCounted

## The frames of a deal (#3367; COOP-8, PRF-2, MP-8): what takes long with a large crew is
## done on a frame of its own, and apps that stop on any of them lose and double nothing.

const CountingStories := preload("res://tests/counting_stories.gd")
## More frames than a deal and the new ship and card take.
const FRAMES: int = 60
const STORIES: String = "stories"
const WRITE: String = "write"
const SHIP: String = "ship"
const CARD: String = "card"
const DRAW: String = "draw"
## The base drops what it kept, or counts the crew (`HubRenewal`).
const BASE: String = "base"


class WatchedText:
	extends HubText
	var drawn: int = 0

	func outside_changed(screen_before: String) -> void:
		drawn += 1
		super.outside_changed(screen_before)


## What the pilot looked at did on each frame.
var _did: Array[Array] = []
var _now: Array = []


func test_each_long_part_has_a_frame_of_its_own() -> String:
	for i: int in 3:
		var bases: CoopDealBases = CoopDealBases.new("frames")
		var problem: String = bases.meet()
		if problem == "":
			problem = bases.agree(0, 1) if i < 2 else bases.agree(1, 2)
		if problem == "":
			problem = _frames_of(bases, i)
		if bases.done(problem) != "":
			return "pilot %d: %s" % [i, problem]
	return ""


func _frames_of(bases: CoopDealBases, i: int) -> String:
	var hub: HubWiring = bases.pilots[i].hub
	var counting: CountingStories = CountingStories.new()
	hub.coop.deals._steps = DealSteps.new(counting, hub.run.roles, HubShipped.components(hub.components_dir))
	var text: WatchedText = WatchedText.new(hub.text.model)
	hub.text = text
	hub._set_outside()
	hub.step_coop(0.0)
	var ship: Callable = hub.coop._ship
	hub.coop._ship = func() -> String:
		_now.append(SHIP)
		return ship.call()
	hub.coop.cards._own = func() -> BaseCard:
		_now.append(CARD)
		return hub.base_card()
	_did.clear()
	for frame: int in FRAMES:
		_now = []
		var asked: int = counting.asked
		var saved: String = FileAccess.get_file_as_string(bases._path(i))
		var drawn: int = text.drawn
		var left: int = hub.renewal._steps.size()
		bases.step(i)
		if counting.asked != asked:
			_now.append(STORIES)
		if FileAccess.get_file_as_string(bases._path(i)) != saved:
			_now.append(WRITE)
		if hub.renewal._steps.size() != left and not hub.renewal._steps.is_empty():  # Its last step is the drawing.
			_now.append(BASE)
		if text.drawn != drawn:
			_now.append(DRAW)
		if not _now.is_empty():
			_did.append(_now)
		for other: int in 3:
			if other != i:
				bases.step(other)
		OS.delay_msec(1)
	# Nothing of it waits for anything but the others' words.
	if _did.any(func(frame: Array) -> bool: return frame.size() > 1):
		return "one frame did %s" % [_did]
	while not _did.is_empty() and _did[0] == [DRAW]:  # The approvals on the list.
		_did.pop_front()
	var order: Array = _did.map(func(frame: Array) -> String: return frame[0])
	if order.count(STORIES) != 1 or order[0] != STORIES:
		return "the stories were not worked out once and first: %s" % [order]
	if order.count(SHIP) != 1 or order.count(CARD) != 1 or order.count(WRITE) != 2 or order.count(BASE) != 2:
		return "it went %s" % [order]
	if order.find(CARD) != order.find(SHIP) + 1 or order.find(SHIP) < order.rfind(DRAW) or order.rfind(DRAW) < order.rfind(BASE):
		return "it went %s" % [order]
	return "" if bases.station(0).lobby.find(hub.coop.lobby.my_id).ship == hub.coop_ship() else "the host has the old ship"


## The lobby changes on the very frame that writes the save: it is drawn on the next one.
func test_a_change_in_the_lobby_is_not_drawn_on_a_frame_that_writes() -> String:
	var bases: CoopDealBases = CoopDealBases.new("changed")
	var problem: String = bases.meet()
	if problem == "":
		problem = bases.agree(0, 1)
	var hub: HubWiring = bases.pilots[1].hub
	var text: WatchedText = WatchedText.new(hub.text.model)
	hub.text = text
	hub._set_outside()
	var saved: String = FileAccess.get_file_as_string(bases._path(1))
	var wrote: bool = false
	for frame: int in FRAMES:
		var drawn: int = text.drawn
		hub.coop.changed = true
		bases.step()
		OS.delay_msec(1)
		if FileAccess.get_file_as_string(bases._path(1)) == saved:
			continue
		wrote = true
		if text.drawn != drawn:
			problem += "the frame that wrote drew as well"
		bases.step(1)
		if text.drawn == drawn:
			problem += "the change was never drawn"
		break
	return bases.done(problem if wrote or problem != "" else "no save was written")


func test_all_apps_stop_on_any_frame() -> String:
	var ends: Dictionary[String, bool] = {}
	for frames: int in 14:
		var bases: CoopDealBases = CoopDealBases.new("any_frame")
		var problem: String = bases.meet()
		var before: Array[String] = bases.total()
		if problem == "":
			problem = bases.agree(1, 2)
		bases.run(frames)
		bases.stop_apps()
		bases.start_apps()
		if problem == "":
			problem = bases.meet()
		bases.run(10)
		if problem == "" and bases.total() != before:
			problem = "goods lost or doubled"
		if problem == "" and not bases.settled():
			problem = "something of the deal is left in a save"
		if problem == "" and bases.told(1) != bases.told(2):
			problem = "they were told %s and %s" % [bases.told(1), bases.told(2)]
		ends[str(bases.told(1))] = true
		if bases.done(problem) != "":
			return "after %d frames: %s" % [frames, problem]
	return "" if ends.size() == 3 else "the cuts met only %s" % [ends.keys()]


## The host launches right after his deal: his ship has the slots of his new crew.
func test_a_launch_waits_for_no_frame() -> String:
	var bases: CoopDealBases = CoopDealBases.new("at_once")
	var problem: String = bases.meet()
	var was: String = bases.pilots[0].hub.coop_ship()
	if problem == "":
		problem = bases.agree(0, 1)
	if problem == "" and not bases.until(func() -> bool: return bases.told(0) == ["done"]):
		problem = "it was never done"
	var station: CoopStation = bases.station(0)
	if problem == "":
		for id: int in [1, 2, 3]:
			station.lobby.set_ready(id, true)
		if station.lobby.find(1).ship != was:
			problem = "the lobby has the new ship already, so this proves nothing"
	if problem == "":
		problem = CoopStationLobby.leave(station)
	if problem == "" and (station.lobby.find(1).ship == was or station.lobby.find(1).ship != bases.pilots[0].hub.coop_ship()):
		problem = "he flies the ship from before the deal"
	return bases.done(problem)


func test_a_lobby_left_meanwhile_gives_the_next_one_nothing_old() -> String:
	var bases: CoopDealBases = CoopDealBases.new("left")
	var station: CoopStation = bases.station(0)
	station.press(CoopStationRows.HOST)
	bases.step(0)
	station.cards.renew(station)
	station.press(CoopStationRows.LEAVE)
	station.press(CoopStationRows.HOST)
	var asked: Array[int] = [0]
	station._ship = func() -> String:
		asked[0] += 1
		return bases.pilots[0].hub.coop_ship()
	bases.run(10)
	return bases.done("" if asked[0] == 0 and station.lobby.cards.state(1) == CoopLobbyCards.THERE else "the new lobby was given the old one's")
