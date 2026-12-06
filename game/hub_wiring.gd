class_name HubWiring
extends RefCounted

## The hub between runs (#1093, CRW-2, CRF-3, CRF-4, RUN-1, RUN-7). When a run
## ends, the end screen's restart press opens the hub instead of flying the next
## run: the run is moved on first (`RunWiring.after_session` banks, adds crew and
## picks the next seed), so what was just banked can be crafted at once.
## Launching saves the profile and fitting, then answers the restart through the
## end screen's fade (CMF-8), so `RunShip` reads the fitting just chosen. A
## refused launch shows its reason and stays in the hub.
##
## When it opens and what it opens on are `HubOpening`'s (#1448). A waiting
## suspended run is resumed once only, through the same fade; one that will not
## resume is discarded, logged, and the hub stays open. A launch discards a
## waiting save; a `--run` launch starts straight into a run, as replays fly.
##
## While open it takes the controls as the dev menu does (decision record
## 0009): the ship gets neutral input and the aiming hand's stick and lower button
## (`AimHand`: right and A, or left and X when left-handed, #1496) drive the hub
## through named actions. Every craft and fit is saved at once. It changes only
## the profile and fitting it was handed (MP-2), reads no comfort setting (the
## walk it is handed does, ARC-3), and sits beside `main.gd`.
##
## Around the pilot it shows the home base room (#1298, `HubRoom`, decision
## record 0012) at the head point, with one figure per rescued miner in its
## tavern (#1769). `HubLaunch` fades the room in on arriving and out on leaving
## (#1396, CMF-8). The pages are on its stations (#1299, `HubStations`), chosen
## by the aiming hand's controller (#1470) or the stick, with sounds (#1401);
## the flat panel is kept only for a room that fails to load. Each station
## stands at its own place (#1772, `HubPlaces`) and choosing one hops the pilot
## there under a fade (`HubHop`). On presets 2 to 4 he also walks and turns
## freely (#1774, `HubWalking`).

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

var _actions: Dictionary = {}
var _camera: Camera3D = null


## Hangs the panel, the room and its stations under `rig`; once only, with `p_walking`.
func attach(rig: Node3D, p_walking: HubWalking = null) -> void:
	if panel != null or rig == null:
		return
	walking = p_walking if p_walking != null else walking
	panel = HubPanel.new()
	rig.add_child(panel)
	room = HubRoom.new()
	rig.add_child(room)
	if room.is_built():
		hop = HubHop.for_room(room)
		var screens: Dictionary = HubPlaces.screen_look() if hop != null else HubScreenLook.load_file()
		stations = HubStations.new(room, HubPanelLook.load_file(), screens)
		rig.add_child(stations)
		if not stations.has_stations():
			stations.queue_free()
			stations = null
			hop = null
		else:
			sounds = HubStationSounds.new(stations)
			rig.add_child(sounds)
	_camera = rig.get_node_or_null("Camera") as Camera3D
	aiming.rig = rig
	launching.attach(_camera, room if room.is_built() else null)


func is_open() -> bool:
	return text != null


## Called on the end screen's restart press. When `session` ended the run,
## moves the run on, opens the hub and returns true; the caller then waits for
## `update` instead of restarting. False, changing nothing, otherwise, and also
## when the hub's data cannot be read, so the next run flies at once as before.
func open_after(p_level_start: LevelStart, session: LocalSession) -> bool:
	if p_level_start.run != null and p_level_start.run.suspended:
		p_level_start.run.suspended = false
		level_start = p_level_start
		return open_for(p_level_start.run)
	if not HubOpening.ends_run(p_level_start, session):
		return false
	level_start = p_level_start
	var config: HubConfig = HubConfig.load_shipped()
	if config.error != "":
		print("%s the hub cannot open, flying the next run: %s" % [LOG_PREFIX, config.error])
		return false
	level_start.source = level_start.run.after_session(session)
	return open_for(level_start.run, config)


## Opens the hub on `p_run`'s profile, crew roles and fitting, with the hub
## file's `config` (the shipped one when not given). False, with a logged
## line, when the hub file is rejected.
func open_for(p_run: RunWiring, config: HubConfig = null) -> bool:
	if config == null:
		config = HubConfig.load_shipped()
	if config.error != "":
		print("%s the hub cannot open: %s" % [LOG_PREFIX, config.error])
		return false
	run = p_run
	var model: HubModel = HubOpening.model_for(run, config, components_dir)
	fitting = model.fitting
	text = HubText.new(model)
	if room != null:
		room.seat_crew(CrewRoster.roles_of(run.profile))  # One figure per rescued miner (#1769).
	if stations != null:
		stations.open(text, true)  # Built over the arrival fade's frames (#1567).
		if hop != null:
			hop.open(stations)  # Under the arrival fade, so the first place needs no hop.
		sounds.opened()
	else:
		if panel == null:
			panel = HubPanel.new()
		panel.open(text)
	_actions = {}
	launching.arrive(walking.preset())  # The docking scene is still on preset 1 (#1826).
	print("%s the hub opens" % LOG_PREFIX)
	return true


## Once per frame, after the dev menu and the shaft panel, with the sampled
## `values`. Returns them unchanged while closed, idle but for the menu button while open.
## The stations also get the aiming hand's analog stick (#1699), so
## `HubStickRepeat` holds a direction until the stick falls under its release
## point rather than `DevMenuWiring.STICK_STEP`. The panel ignores the key.
func read(values: Dictionary) -> Dictionary:
	if not is_open():
		return values
	var hand: String = aiming.hand()
	_actions = DevMenuWiring.actions(values, hand)
	_actions[HubStickRepeat.STICK_KEY] = AimHand.stick_in(values, hand)
	_actions = walking.mask(_actions, hop, stations)  # A turn never steps a station (#1774).
	walking.take(values)
	return DevMenuWiring.neutral(values)


## Once per frame with the panel's and room's place `head_point` and the frame's
## `seconds` (closed, it only runs the fade in). True on the frame a resume, or a
## launch whose fade out is dark, passes: saved, closed, and the caller flies the
## run's level. The panel and the fades hold still while the session is paused.
func update(paused: bool, head_point: Transform3D, seconds: float = 0.0) -> bool:
	if stations != null and is_open():
		stations.build_on()  # The stations' pictures, over the arrival fade's frames (#1567).
	walking.step(hop, stations, seconds, paused or launching.is_launching() or launching.holding() or not is_open())
	if hop != null:
		# A launch's fade out only darkens: a hop under it holds its cover.
		launching.cover = hop.follow(stations, 0.0 if paused or launching.is_launching() else seconds) if is_open() else 0.0
	var due: bool = launching.advance(0.0 if paused else seconds, stations != null and stations.opening())
	if not is_open():
		return false
	if due:
		launch()
		return true
	panel.transform = head_point
	if room != null:
		HubHop.hang(hop, room, head_point)  # Only a recentre or a hop moves the room.
		if not room.visible:
			room.show_for(_camera)  # Placed first, so it never shows a frame at the rig origin.
	if paused or _actions.is_empty() or launching.is_launching() or launching.holding():  # Not pressed, leaving or docking.
		return false
	var before: Dictionary = HubSoundTable.state(stations) if stations != null else {}
	if stations != null:
		_point()
	var result: Dictionary = stations.update(_actions) if stations != null else panel.update(_actions)
	if sounds != null:
		sounds.hear(before, result, seconds)
	if result.is_empty() or str(result["reason"]) != "":
		return false
	match str((result["pressed"] as Dictionary).get("action", "")):
		HubText.ACTION_CRAFT:
			save_profile()
		HubText.ACTION_FIT, HubText.ACTION_MOVE, HubText.ACTION_STRIP:
			save_fitting()
		HubText.ACTION_LAUNCH:
			launching.start()  # `launch` runs once the view is dark.
		HubText.ACTION_RESUME:
			return resume_run()
	return false


## The launch row: saves, discards a waiting run, starts a new run after a
## suspend, and closes; the caller flies the run's current level.
func launch() -> void:
	save_profile()
	save_fitting()
	if run.saves != null and run.saves.has_save():
		print("%s a new run scraps the suspended one" % LOG_PREFIX)
		if not run.saves.discard():
			print("%s %s" % [LOG_PREFIX, run.saves.message])
	HubLaunch.start_run(run, text.model.first_mine if text != null else null)  # Through the door's first mine (#1920).
	if level_start != null:
		level_start.source = run.level_source()
	close()
	print("%s launching from the hub" % LOG_PREFIX)


## The resume row: takes the waiting save and rebuilds the run on it. True,
## with the hub closed, when the caller should fly the run's level; false,
## with one logged line, the save discarded and the hub open, otherwise.
func resume_run() -> bool:
	var saves: RunSaveStore = run.saves if run != null else null
	var saved: RunSave = saves.take() if saves != null else null
	if saved == null or not run.resume(saved):
		var reason: String = "no save store" if saves == null else (saves.message if saved == null else run.error)
		print("%s the suspended run cannot resume, discarding it: %s" % [LOG_PREFIX, reason])
		if saves != null:
			saves.discard()
		if text != null:
			text.model.set_waiting(null)
			text.move(0)
		return false
	save_profile()
	save_fitting()
	if level_start != null:
		level_start.source = run.level_source()
	close()
	launching.left()
	return true


## The walk's turn (rad/s) and speed (m/s) this frame, for the vignette (#1774).
func walk_motion() -> Vector2:
	return walking.motion(hop) if is_open() else Vector2.ZERO


## The scene's fade's opacity: dark while the hub is open, then the fade in.
func alpha() -> float:
	return 1.0 if is_open() else launching.alpha()


func close() -> void:
	text = null
	_actions = {}
	if stations != null:
		stations.close()
	if panel != null:
		panel.close()
	if room != null:
		room.hide_room()


## The refused press's reason the hub shows, or "".
func reason_text() -> String:
	if stations != null:
		return stations.reason_text()
	return panel.reason_text() if panel != null else ""


## Hands the stations the aiming hand's ray in the room's space; a controller
## that is not tracked points at nothing.
func _point() -> void:
	var held: Dictionary = aiming.pose()
	if not bool(held["tracked"]) or room == null:
		return
	var aim: Transform3D = held["aim"]
	var to_room: Transform3D = room.transform.affine_inverse()
	stations.point(to_room * aim.origin, to_room.basis * -aim.basis.z)


## Saves the run's profile; a failure is logged and the hub stays usable.
func save_profile() -> void:
	if run != null and run.store != null and not run.store.save(run.profile):
		print("%s the profile was not saved: %s" % [LOG_PREFIX, run.store.message])


## Saves the hub's fitting; a failure is logged and the hub stays usable.
func save_fitting() -> void:
	var store: FittingStore = run.ship.fittings if run != null else null
	if store != null and fitting != null and not store.save(fitting):
		print("%s the fitting was not saved: %s" % [LOG_PREFIX, store.message])
