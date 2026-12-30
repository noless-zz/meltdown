extends RefCounted

## The `base_card_shown` check (#3293, COOP-7, MP-1, CRW-2, CRW-5, decision
## record 0005), lane-b's file under `acceptance/checks/`. In `suites/m5.json`:
##
##     {"id": "base_card_shown", "run": 12345, "preset": 1, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "base_card_shown"]}
##
## After the replay the base opens on the run with its profile and fitting in
## scratch files, and then shows a made-up pilot's base (`made_up`), whose crew,
## ship and logbook are unlike the profile's own. The tavern must hold that
## pilot's miners with their ranks and stories, the cradle ship their guns and
## parts, the billboard their numbers, and only the Co-op station and the dock hatch may be offered.
## The view may change only under a full cover. Then the pilot's own base comes
## back as it was, with both files' bytes unchanged and the pilot at the hatch (#3294).
##
## Pictures from the visit: `<step id>_seat.png` from the seat, `_ship.png` from
## beside the cradle, `_tavern.png` from the tavern's stand and `_log.png` of the
## billboard, which must not be one flat colour. A headless display skips them. The longest frame of script in the
## opening and in each change is measured and never judged: it is the headset's.

const CHECK: String = "base_card_shown"
const PROFILE_FILE: String = "user://meltdown_acceptance_base_card_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_card_fitting.json"
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/base_ship_check.gd")
const LOG_CHECK: GDScript = preload("res://acceptance/checks/log_billboard_check.gd")
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
## Far more frames than a change and its fades take.
const FRAMES_MAX: int = 1200
const MINERS: int = 23
const STORY_SEED: int = 4711
const LOGBOOK: Dictionary = {"runs_started": 40, "runs_won": 12, "runs_lost": 28, "levels_escaped": 61, "deepest_level": 7,
	"miners_rescued": 23, "components_banked": 512}


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_visit.bind(base), _shoot.bind(base, step.id), _come_home.bind(base)])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The card of a pilot nobody is: every role and rank in the crew, every slot
## of the ship filled and every number of the logbook another one.
static func made_up(roles: CrewRoles, miners: int = MINERS) -> BaseCard:
	var pilot: Profile = Profile.new()
	for i: int in miners:
		pilot.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: roles.ids[i % roles.ids.size()],
			Profile.CREW_RANK: i % CrewRanks.shipped().count() + 1})
	pilot.story_seed = STORY_SEED
	pilot.stats = ProfileStats.from_dict(LOGBOOK)
	var fitted: Fitting = Fitting.new()
	fitted.primary = ["arc_lance", "needle_gun"]
	fitted.secondary = ["wisp_seeker", "breaker_charge"]
	fitted.utility = ["mine_scanner", "wide_radar"]
	fitted.parts = {"shield": "lattice_shield", "hull": "layered_plating", "engine": "torsion_drive"}
	return BaseCard.of(pilot, fitted, roles)


## What is wrong with the base `hub` shows for `card`, or "".
static func shown_problem(hub: HubWiringBase, card: BaseCard) -> String:
	var crowd: HubTavernCrowd = hub.room.crowd
	if crowd.shown_roles != card.crew_roles or crowd.shown_ranks != card.crew_ranks:
		return "the tavern shows %d miners, not the card's %d with their ranks" % [crowd.shown(), card.crew_roles.size()]
	if hub.stories.told != card.stories(CrewStories.shipped(hub.run.roles)) or hub.stories.told.has(""):
		return "the miners tell other stories than at home"
	var mounts: HubShipMounts = HubShipMounts.of(hub.room)
	for slot: String in FittingSlots.filled(card.fitting):
		if not mounts.pieces.has(slot) or not mounts.pieces[slot].visible \
				or mounts.piece_items[slot] != FittingSlots.get_id(card.fitting, slot):
			return "the ship shows \"%s\" at %s, not %s" % [mounts.piece_items.get(slot, ""), slot,
				FittingSlots.get_id(card.fitting, slot)]
	var numbers: Array[String] = []
	for gauge: Node3D in hub.stations.billboard.gauges():
		numbers.append((gauge.get_node(HubLogFigure.FIGURE) as Label3D).text)
	var wanted: Array[String] = []
	for key: String in ProfileStats.KEYS:
		wanted.append(str(int(card.stats.get(key))))
	return "" if numbers == wanted else "the billboard reads %s, not %s" % [numbers, wanted]


## Asks for the base of `card` (null: home) and flies frames until it is there;
## "" or what went wrong. The longest frame goes to `measured` as `noted_as`.
static func change(main: Node, hub: HubWiring, card: BaseCard, measured: Dictionary, noted_as: String) -> String:
	var refused: String = hub.show_base(card)
	if refused != "":
		return "the base cannot be shown: %s" % refused
	var seen: Transform3D = hub.room.transform
	var text: HubText = hub.text
	var longest: int = 0
	for frame: int in FRAMES_MAX:
		var before: int = Time.get_ticks_usec()
		ROOM_CHECK._frame(main, {})
		longest = maxi(longest, Time.get_ticks_usec() - before)
		if (hub.text != text or not hub.room.transform.is_equal_approx(seen)) and ROOM_CHECK.room_fade(hub.launching) < 1.0:
			return "the base changed under a cover of %.2f" % ROOM_CHECK.room_fade(hub.launching)
		seen = hub.room.transform
		text = hub.text
		if not hub.visit.changing() and ROOM_CHECK.room_fade(hub.launching) <= 0.0:
			measured[noted_as] = snappedf(longest / 1000.0, 0.01)
			return ""
	return "the change took over %d frames" % FRAMES_MAX


static func _visit(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if hub.stations == null or hub.stories == null:
		return "the base has no stations or tells no stories"
	hub.save_profile()  # So there are files whose bytes can stay as they are.
	hub.save_fitting()
	base.measured["own"] = _own(hub)
	var card: BaseCard = made_up(hub.run.roles)
	if card.error != "":
		return card.error
	var problem: String = change(base.runner.main, hub, card, base.measured, "visit_longest_frame_ms")
	if problem == "":
		problem = shown_problem(hub, card)
	if problem == "" and hub.stations.ids != HubVisit.OFFERED:
		problem = "the visited base offers %s" % [hub.stations.ids]
	return problem


## The words of the billboard and signs had their frames since `_visit`.
static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	var hub: HubWiring = base.hub
	var room: HubRoom = hub.room
	var at: Vector3 = room.ship().position
	var side: Vector3 = room.ship().transform.basis.x.normalized() * SHIP_CHECK.BESIDE_M
	var stand: Transform3D = hub.hop.places.stand.eye()
	for view: Array in [["seat", Vector3.ZERO, at], ["ship",
			Vector3(at.x + side.x, SHIP_CHECK.STANDING_EYE_M - room.spec.eye_height, at.z + side.z), at],
			["tavern", stand.origin, stand * Vector3.FORWARD]]:
		base.measured["screenshot_%s" % view[0]] = LAYOUT_CHECK._view(base.runner, room, "%s_%s" % [step_id, view[0]],
			view[1], view[2])
	return base.note_shot("log", LOG_CHECK.picture(base.runner, room, hub.stations.billboard, "%s_log" % step_id,
		hub.hop.places.billboard_eye()))


static func _come_home(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var problem: String = change(base.runner.main, hub, null, base.measured, "home_longest_frame_ms")
	if problem == "":
		problem = shown_problem(hub, BaseCard.of(hub.run.profile, hub.fitting, hub.run.roles))
	if problem == "" and base.measured["own"] != _own(hub):
		problem = "home again it is %s, before it was %s" % [_own(hub), base.measured["own"]]
	if problem == "" and (hub.stations.chosen_id() != HubDock.STATION or not hub.hop.arrived):
		problem = "home again he is at %s, not at the hatch" % hub.stations.chosen_id()
	base.summary = "a made-up pilot's %d miners, ship and logbook were shown, and the pilot's own again" % MINERS
	return problem


## The pilot's own files and what his base offers.
static func _own(hub: HubWiring) -> Array[String]:
	return [FileAccess.get_file_as_string(PROFILE_FILE).sha256_text(), FileAccess.get_file_as_string(FITTING_FILE).sha256_text(),
		" ".join(hub.stations.ids)]
