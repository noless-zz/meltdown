class_name HubWiringBase
extends RefCounted

## The hub's state and its small read, close and save helpers, split from
## `HubWiring` (#2070, DEV-1) so the wiring that opens, steps and leaves the hub
## stays under the line as the base grows. `HubWiring` extends it, so every
## field, constant and function here is still reached through `HubWiring` and
## through the tests that hold one. Like it, it changes only the profile and
## fitting it was handed (MP-2) and reads no comfort setting (ARC-3).

const LOG_PREFIX: String = "[meltdown run]"

## Under the rig origin once `attach` has run; made unattached by `open_for` in
## tests. Shown only when there are no stations (the room did not load).
var panel: HubPanel = null
## The pages on the room's stations; null when the room was not built.
var stations: HubStations = null
## The hops between the stations' places (#1772); null when the room or its places were not read.
var hop: HubHop = null
## The free walk's controls and preset (#1774); `attach` is handed it.
var walking: HubWalking = HubWalking.new()
## Their sounds (#1401); null without stations.
var sounds: HubStationSounds = null
## The home base room under the rig origin once `attach` has run; null in tests without it.
var room: HubRoom = null
## The miners' stories in its tavern (#2939); null without stations or a crowd.
var stories: HubStories = null
## The open hub's text; null while closed.
var text: HubText = null
## The run the hub launches; kept after closing.
var run: RunWiring = null
## The fitting the hub changes, saved through `run.ship.fittings`.
var fitting: Fitting = null
## Where component files are read; tests may point it elsewhere.
var components_dir: String = ComponentList.COMPONENTS_DIR

## The scene's level start, kept by `open_after` so a launch or resume can
## name the level to fly; null when opened by `open_for` alone (tests).
var level_start: LevelStart = null
var launching: HubLaunch = HubLaunch.new()  # The glow, sound and fades of leaving and arriving (#1396).
## The hand whose aim picks stations and slots (#1470); its rig is set by `attach`.
var aiming: AimHand = AimHand.new()
## The Co-op station's lobby and screens (#2297); made when the hub first opens.
var coop: CoopStation = null

## Another pilot's base shown in the room (#3293), and the hatch that leads there (#3294).
var visit: HubVisit = HubVisit.new()
var dock: HubDock = HubDock.new()
var transfer: HubTransfer = HubTransfer.new()  # The terminal beside it (#3337).
var renewal: HubRenewal = HubRenewal.new()  # The base after a deal (#3338).
var pilots: HubPilots = HubPilots.new()  # The teammates in the same base (#3298).
var gather: HubGather = HubGather.new()  # The team at the host's base before a launch (#3295).

var _actions: Dictionary = {}
## Whether a build waits to be saved: the next `update`, or the close, saves it.
var _save_due: bool = false
var _camera: Camera3D = null


func is_open() -> bool:
	return text != null


## The walk's turn (rad/s) and speed (m/s) this frame, for the vignette (#1774).
func walk_motion() -> Vector2:
	return walking.motion(hop) if is_open() else Vector2.ZERO


## The scene's fade's opacity: dark while the hub is open, then the fade in.
func alpha() -> float:
	return 1.0 if is_open() else launching.alpha()


## Shows the base of `card` in place of the pilot's own, under a fade; null
## brings his own back (`HubVisit`, #3293). Returns why it cannot, or "".
func show_base(card: BaseCard) -> String:
	return visit.show(self, card)


func close() -> void:
	save_if_due()
	visit.end(self)
	dock.close()
	transfer.close()
	renewal.close()
	pilots.close()
	text = null
	if coop != null:
		coop.stop()  # Leaves its lobby and stops listening on the network.
	_actions = {}
	if stories != null:
		stories.hide()
	if stations != null:
		stations.close()
	if panel != null:
		panel.close()
	if room != null:
		room.hide_room()


## One frame of the miners' stories (#2939) with the hand's `aim` in the room's
## space, null when it means no miner. None shows unless the pilot is `free`:
## using no station, on no hop.
func tell_story(aim: Variant, seconds: float, free: bool) -> void:
	if stories == null:
		return
	if not free or _camera == null or stations.in_use != "" or (hop != null and hop.hopping()):
		stories.hide()
		return
	stories.follow(room.transform.affine_inverse() * _camera.transform, aim, seconds)


## The refused press's reason the hub shows, or "".
func reason_text() -> String:
	if stations != null:
		return stations.reason_text()
	return panel.reason_text() if panel != null else ""


## This player's fitted ship as a co-op lobby sends it (#2297): the ship the
## next run would fly, with the salvage slots (#3250) and the seconds of meltdown (#3251) this pilot's own crew adds, so
## the host's lobby holds the real fitting.
func coop_ship() -> String:
	if run == null or run.ship == null:
		return ""
	var tuning: ShipTuning = run.ship.tuning_for(run.profile, run.roles)
	var crew: CrewBonus = RunLevelTerms.crew_bonus(run)
	return ReplayShipLines.ship_text(tuning, tuning.loadout, crew.hold_slots, crew.meltdown_seconds)


## What this pilot's base shows a visitor (#3292): the crew, the fitting as it is now
## and the Logbook.
func base_card() -> BaseCard:
	if run == null:
		return BaseCard.failed("no run at the base")
	return BaseCard.of(run.profile, fitting, run.roles)


## Hands the open hub's text the stations whose rows come from the lobby: the Co-op board
## (#2297), the dock hatch (#3294) and the transfer terminal (#3337).
func _set_outside() -> void:
	text.outside["coop"] = coop
	text.outside[HubDock.STATION] = dock
	text.outside[HubTransfer.STATION] = transfer
	dock.coop = coop
	transfer.coop = coop


## One frame of the Co-op station: hears the network, and redraws when what
## it shows changed (`HubText.outside_changed`).
func step_coop(seconds: float) -> void:
	if coop == null or text == null:
		return
	coop.poll(seconds)
	if level_start != null and level_start.coop != null and level_start.coop.lobby_guest != null:
		level_start.coop.lobby_guest.keep_open()  # While the launch plays, before the level is built (#3148).
	gather.step(self, seconds)
	coop.changed = coop.deals.follow(self) or coop.changed  # An agreed list and the saves (#3336).
	if not coop.changed and not coop.deals.draw_due:
		renewal.follow(self)  # Only on a frame that neither draws nor writes a save (#3367).
	if coop.flight != null:
		_launch_coop(coop.take_flight())
	if coop.changed and not coop.deals.draw_due:  # Else a later frame draws it all.
		coop.changed = false
		_draw_outside()
	var differs: bool = dock.follow(self, seconds)
	if (transfer.follow(self, seconds) or differs) and not coop.deals.draw_due:
		_draw_outside()
	pilots.follow(self, seconds)


## Draws the stations after the lobby changed what one of them shows.
func _draw_outside() -> void:
	text.outside_changed(HubOutside.shown_screen(text))
	if stations != null and not visit.working():  # Its last step draws them all.
		stations.redraw()


## Hands the station's co-op level to the level start and starts the
## launch's fade; `launch` flies it once the view is dark. The host starts the
## team's own run (`CoopRun`, #2391) with a newly picked seed, as each solo run
## has, so hosting again is not the same mines (#2993), as long as the host's
## next solo run (#2996); a joiner flies the host's. The run waiting at the base is left as it is. The logged run seed is
## what a report needs to fly the run again.
func _launch_coop(flight: CoopFlight) -> void:
	if level_start == null:
		flight.stop()
		print("%s no level start to fly the co-op level" % LOG_PREFIX)
		return
	if flight.is_host() and flight.coop_run == null:  # A kept run is on the flight already (#3207).
		var finished: int = run.profile.stats.runs_won if run != null and run.profile != null else 0
		flight.start_run(RunOutcome.new_seed(run) if run != null else LevelSwitch.random_seed(), finished)
	print("%s co-op launch %s: run seed %d, level seed %d" % [LOG_PREFIX,
		"as host" if flight.is_host() else "as joiner", flight.run_seed, flight.level_seed])
	level_start.coop = flight
	launching.start()


## Saves the profile a build left unsaved on the frame before (#2585): writing,
## reading back and renaming the file stood on top of the build's own frame.
func save_if_due() -> void:
	if _save_due:
		save_profile()


## Saves the run's profile; a failure is logged and the hub stays usable.
func save_profile() -> void:
	_save_due = false
	if run != null and run.store != null and not run.store.save(run.profile):
		print("%s the profile was not saved: %s" % [LOG_PREFIX, run.store.message])


## Saves the hub's fitting; a failure is logged and the hub stays usable.
func save_fitting() -> void:
	var store: FittingStore = run.ship.fittings if run != null else null
	if store != null and fitting != null and not store.save(fitting):
		print("%s the fitting was not saved: %s" % [LOG_PREFIX, store.message])
