extends RefCounted

## The `base_transfer` check (#3338; COOP-8, COOP-7, CRW-1, CRW-5, CMF-8, decision records
## 0005 and 0031), lane-b's file under `acceptance/checks/`. In `suites/m5.json`:
##
##     {"id": "base_transfer", "run": 12345, "preset": 1, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "base_transfer"]}
##
## After the replay the base opens and its pilot hosts a lobby on this machine. A second
## whole pilot with a save of his own (`AcceptanceBaseMate`) joins over 127.0.0.1 and comes
## to this base. At the transfer terminal the two first fill a list, which is closed and
## must move nothing. Then the pilot gives two components for a Cargo Rigger, with the
## stick and A, and both approve.
##
## Both saves on disk must have the goods once. The tavern must show the newcomer with the
## story he told in the other base, changed only under a full cover, with the terminal
## still in use. The teammate's base, which the pilot goes to see, must be without him.
## Last the host launches from there: in the level his ship must hold one thing more than
## before the deal and the teammate's one less. That leaves the scene on a level whose game
## is closed, so it is the step's last check.
##
## Pictures: `<step id>_list.png` of the terminal with the full list and `_tavern.png` of
## the newcomer in the tavern. A headless display skips them.

const CHECK: String = "base_transfer"
const PROFILE_FILE: String = "user://meltdown_acceptance_base_transfer_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_transfer_fitting.json"
const MATE_FILE: String = "user://meltdown_acceptance_base_transfer_mate.json"
const CARD_CHECK: GDScript = preload("res://acceptance/checks/base_card_shown_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const LAUNCH: GDScript = preload("res://acceptance/acceptance_base_mate_launch.gd")
const COMPONENTS: Array[String] = ["scrap_alloy", "circuit_shards", "cell_salts", "core_glass"]
const BANKED: int = 12
const RIGGER: String = "cargo_rigger"
## What both can put on a list, one of each: as many kinds as a side has room for.
const KINDS: Array[String] = ["scrap_alloy:0", "circuit_shards:0", "cell_salts:0", "core_glass:0", "surveyor:1",
	"shield_tech:1", "reactor_hand:1"]
const OWN_KIND: String = "surveyor:2"
const MATES_KIND: String = RIGGER + ":1"
## Where the teammate stands from the terminal's place, looking at it: at the pilot's side.
const BESIDE_M: float = 0.7


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var level_start: LevelStart = runner.main.get("level_start") as LevelStart
	if level_start != null and level_start.run != null and level_start.run.profile != null:
		_stock(level_start.run.profile, {Profile.CREW_ROLE: "surveyor", Profile.CREW_RANK: 2})
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	if base.problem != "":
		base.run(frames)
		return
	var mate: AcceptanceBaseMate = _mate()
	frames.on_end(func() -> void:
		mate.stop()
		AcceptanceDrawnBase.remove_scratch([MATE_FILE]))
	var steps: Array[Callable] = [_meet.bind(base, mate)]
	steps.append_array(AcceptancePicture.show_and_take(base, SHIP_CHECK.SHOT_FOLDER, "%s_list.png" % step.id,
		"screenshot_list", _fill_the_list.bind(base, mate)))
	steps.append_array([_close_it.bind(base, mate), _hand_over.bind(base, mate), _judge_saves.bind(base, mate),
		_judge_tavern.bind(base, mate), _shoot_tavern.bind(base, step.id), _see_the_other_base.bind(base, mate),
		LAUNCH.fly.bind(base, mate)] as Array[Callable])
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## Something of every kind in the terminal's way, and one `miner` more.
static func _stock(profile: Profile, miner: Dictionary) -> void:
	for id: String in COMPONENTS:
		profile.bank({id: BANKED - profile.count_of(id)})
	miner[Profile.CREW_ID] = "%s%d" % [CrewRoster.ID_PREFIX, profile.crew.size() + 1]
	profile.crew.append(miner)


## The store gives him his numbers as it first reads the save, as it does every pilot.
static func _mate() -> AcceptanceBaseMate:
	var profile: Profile = Profile.new()
	for role: String in ["surveyor", "shield_tech", "reactor_hand"]:
		profile.crew.append({Profile.CREW_ID: "%s%d" % [CrewRoster.ID_PREFIX, profile.crew.size() + 1], Profile.CREW_ROLE: role,
			Profile.CREW_RANK: 1})
	_stock(profile, {Profile.CREW_ROLE: RIGGER, Profile.CREW_RANK: 1})
	ProfileStore.new(MATE_FILE).save(profile)
	return AcceptanceBaseMate.new(3338, MATE_FILE)


## The teammate joins, comes to this base and stands beside the terminal's place.
static func _meet(base: AcceptanceDrawnBase, mate: AcceptanceBaseMate) -> String:
	var hub: HubWiring = base.hub
	if hub.stations == null or hub.stories == null or not hub.stations.ids.has(HubTransfer.STATION):
		return "the base has no transfer terminal"
	hub.save_profile()
	hub.coop.server_address = ""  # Nothing reaches the owner's room server or the network.
	hub.coop.beacon_address = AcceptanceBaseMate.LOCAL
	hub.coop.beacon_port = 9
	var refused: String = hub.coop.press(CoopStationRows.HOST)
	if refused == "":
		refused = mate.join(hub.coop.lobby_host.port)
	if refused != "":
		return refused
	base.measured["own_crew"] = hub.run.profile.crew.size()
	base.measured["own_hold"] = LAUNCH.slots(hub)
	base.measured["mates_hold"] = LAUNCH.slots(mate.hub)
	var place: Transform3D = hub.hop.places.eye(hub.hop.places.index_of(HubTransfer.STATION))
	mate.head = place * Transform3D(Basis(), Vector3(BESIDE_M, 0.0, 0.0))
	mate.base_id = 1
	if not mate.fly(base, func() -> bool: return _may_deal(hub)):
		return "the two never met at the base: %s" % mate.hub.coop.join_problem
	mate.pause(base)
	return ""


## Both sides with all the kinds they have room for. The pilot opens the terminal himself.
static func _fill_the_list(base: AcceptanceDrawnBase, mate: AcceptanceBaseMate) -> String:
	var hub: HubWiring = base.hub
	if not AcceptanceBaseWalk.choose_station(base.runner.main, hub, HubTransfer.STATION):
		return "the terminal was not taken into use"
	if not mate.fly(base, func() -> bool: return hub.transfer.list() != null and mate.hub.transfer.list() != null):
		return "no list opened"
	for terminal: HubTransfer in [hub.transfer, mate.hub.transfer]:
		for kind: String in KINDS + [OWN_KIND if terminal == hub.transfer else MATES_KIND]:
			var refused: String = terminal.press(HubTransfer.KIND + kind) + terminal.press(HubTransfer.MORE)
			if refused != "":
				return "%s is not taken: %s" % [kind, refused]
		terminal.press(HubTransfer.BACK)
		terminal.press(HubTransfer.BACK)
	if not mate.fly(base, mate.reads_as.bind(hub)):
		return "the two never read one list"
	base.measured["kinds_listed"] = hub.transfer.given().size() + mate.hub.transfer.given().size()
	return "" if base.measured["kinds_listed"] == 2 * (KINDS.size() + 1) else "the list has %d kinds" % base.measured["kinds_listed"]


static func _close_it(base: AcceptanceDrawnBase, mate: AcceptanceBaseMate) -> String:
	var hub: HubWiring = base.hub
	var problem: String = mate.tell(base, [HubTransfer.CLOSE])
	if problem == "" and not mate.fly(base, func() -> bool: return mate.hub.transfer.list() == null and mate.hub.transfer.news() != ""):
		problem = "the teammate never heard that the list is closed"
	mate.hub.transfer.press(HubTransfer.READ)
	mate.pause(base)
	if problem == "" and (hub.run.profile.crew.size() != base.measured["own_crew"] or hub.run.profile.count_of("scrap_alloy") != BANKED):
		problem = "a closed list moved something"
	return problem


static func _hand_over(base: AcceptanceDrawnBase, mate: AcceptanceBaseMate) -> String:
	var hub: HubWiring = base.hub
	var problem: String = mate.tell(base, ["%s%d" % [HubTransfer.DEAL, AcceptanceBaseMate.ID]])
	if problem == "" and not mate.fly(base, func() -> bool: return hub.transfer.list() != null and mate.hub.transfer.list() != null):
		problem = "no second list opened"
	if problem != "":
		return problem
	base.measured["story"] = _story_of(mate)
	for action: String in [HubTransfer.KIND + MATES_KIND, HubTransfer.MORE, HubTransfer.BACK, HubTransfer.BACK]:
		problem += mate.hub.transfer.press(action)
	if problem == "":
		problem = mate.tell(base, [HubTransfer.COMPONENTS, HubTransfer.KIND + "scrap_alloy:0", HubTransfer.MORE,
			HubTransfer.BACK, HubTransfer.KIND + "core_glass:0", HubTransfer.MORE, HubTransfer.BACK, HubTransfer.BACK])
	if problem == "" and not mate.fly(base, mate.reads_as.bind(hub)):
		problem = "the two never read one list"
	mate.pause(base)
	if problem == "":
		problem = mate.hub.transfer.press(HubTransfer.APPROVE)
	if problem == "" and not mate.fly(base, func() -> bool: return hub.transfer.list().other_approved):
		problem = "his approval never came"
	if problem == "":
		problem = mate.tell(base, [HubTransfer.APPROVE])
	return problem if problem != "" else _watch_the_tavern(base, mate)


## Until the newcomer is there and the view clear; "" or what was wrong on the way.
static func _watch_the_tavern(base: AcceptanceDrawnBase, mate: AcceptanceBaseMate) -> String:
	var hub: HubWiring = base.hub
	var crowd: HubTavernCrowd = hub.room.crowd
	var longest: int = 0
	for frame: int in AcceptanceBaseMate.FRAMES_MAX:
		var before: Array[String] = crowd.shown_roles
		mate.step()
		var began: int = Time.get_ticks_usec()
		AcceptanceBaseWalk._frame(base.runner.main, {}, Vector2.ZERO)
		longest = maxi(longest, Time.get_ticks_usec() - began)
		var cover: float = ROOM_CHECK.room_fade(hub.launching)
		if crowd.shown_roles != before and cover < 1.0:
			return "the tavern changed under a cover of %.2f" % cover
		if hub.stations.in_use != HubTransfer.STATION:
			return "the terminal was left"
		if crowd.shown() > int(base.measured["own_crew"]) and not hub.visit.changing() and cover <= 0.0:
			base.measured["longest_frame_ms"] = snappedf(longest / 1000.0, 0.01)  # The headset's to judge, not this.
			return ""
		OS.delay_usec(100)
	return "the newcomer never sat in the tavern"


static func _judge_saves(base: AcceptanceDrawnBase, mate: AcceptanceBaseMate) -> String:
	if not mate.fly(base, func() -> bool: return _saved(PROFILE_FILE).deals.is_empty() and _saved(MATE_FILE).deals.is_empty()):
		return "a save still has something of the deal"
	var mine: Profile = _saved(PROFILE_FILE)
	var his: Profile = _saved(MATE_FILE)
	for id: String in COMPONENTS:
		var given: int = 1 if id in ["scrap_alloy", "core_glass"] else 0
		if mine.count_of(id) != BANKED - given or his.count_of(id) != BANKED + given:
			return "the saves have %d and %d of %s" % [mine.count_of(id), his.count_of(id), id]
	if mine.crew.size() != int(base.measured["own_crew"]) + 1 or mine.crew[-1][Profile.CREW_ROLE] != RIGGER:
		return "the pilot's save has a crew of %d" % mine.crew.size()
	return "" if his.crew.size() == KINDS.size() - COMPONENTS.size() and not CrewRoster.roles_of(his).has(RIGGER) \
		else "the teammate's save still has his rigger"


static func _judge_tavern(base: AcceptanceDrawnBase, _mate_too: AcceptanceBaseMate) -> String:
	var hub: HubWiring = base.hub
	var problem: String = CARD_CHECK.shown_problem(hub, hub.base_card())
	if problem == "" and hub.stories.told[-1] != base.measured["story"]:
		problem = "the newcomer tells \"%s\", at the teammate's it was \"%s\"" % [hub.stories.told[-1], base.measured["story"]]
	if problem == "" and LAUNCH.slots(hub) != int(base.measured["own_hold"]) + 1:
		problem = "the next ship holds %d more, not one more than %d" % [LAUNCH.slots(hub), base.measured["own_hold"]]
	return problem


## The newcomer from the tavern's stand.
static func _shoot_tavern(base: AcceptanceDrawnBase, step_id: String) -> String:
	var hub: HubWiring = base.hub
	base.measured["screenshot_tavern"] = LAYOUT_CHECK._view(base.runner, hub.room, "%s_tavern" % step_id,
		hub.hop.places.stand.eye().origin, hub.stories.finder.chest(hub.room.crowd.shown() - 1))
	return ""


static func _see_the_other_base(base: AcceptanceDrawnBase, mate: AcceptanceBaseMate) -> String:
	var hub: HubWiring = base.hub
	AcceptanceBaseWalk.leave_station(base.runner.main, hub)
	mate.base_id = AcceptanceBaseMate.ID
	var to: String = "%s%d" % [HubDock.VISIT, AcceptanceBaseMate.ID]
	if not AcceptanceBaseWalk.choose_station(base.runner.main, hub, HubDock.STATION) \
			or not AcceptanceBaseWalk.press_in_station(base.runner.main, hub, AcceptanceBaseMate.row(HubDock.STATION, to)):
		return "the hatch does not lead to the teammate's base"
	if not mate.fly(base, func() -> bool: return hub.visit.card != null and not hub.visit.changing() \
			and ROOM_CHECK.room_fade(hub.launching) <= 0.0):
		return "the teammate's base was never shown"
	var problem: String = CARD_CHECK.shown_problem(hub, mate.hub.base_card())
	if problem == "" and hub.room.crowd.shown_roles.has(RIGGER):
		problem = "who went still sits in the teammate's tavern"
	return problem


static func _may_deal(hub: HubWiring) -> bool:
	var others: Array[CoopLobbyPlayer] = hub.transfer.others()
	return others.size() == 1 and hub.transfer.may_deal(others[0])


## What the one who is given away tells in the teammate's base.
static func _story_of(mate: AcceptanceBaseMate) -> String:
	return CrewStories.shipped(mate.level_start.run.roles).of_crew(mate.profile())[CrewRoster.roles_of(mate.profile()).find(RIGGER)]


static func _saved(path: String) -> Profile:
	return Profile.parse_json(FileAccess.get_file_as_string(path))
