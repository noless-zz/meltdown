class_name HubWiring
extends HubWiringBase

## The hub between runs (#1093, CRW-2, CRF-3, CRF-4, RUN-1, RUN-7). When a run
## ends, the end screen's restart press opens the hub instead of flying the next
## run: the run is moved on first (`RunLevelEnd.after_session` banks, adds crew and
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
## through named actions. A fit is saved at once, a craft on the next frame (#2585). It changes only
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
## freely (#1774, `HubWalking`). A miner he points at or stands by tells a
## short story (#2939, `HubStories`). `show_base` draws another pilot's base in
## the same room (#3293, `HubVisit`).
##
## Its fields and its read, close and save helpers are `HubWiringBase`'s (#2070).

## What the Co-op station tells a pilot whose game ended early (#3208).
var coop_words: CoopHomeWords = CoopHomeWords.new()
## The talk microphone's permission, which the Co-op station shows and asks for (#3271).
var microphone: VoiceMicPermission = null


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
			stories = HubStories.for_room(room)
			dock.hang(room)
	_camera = rig.get_node_or_null("Camera") as Camera3D
	if room.is_built():
		pilots.hang(room, _camera, rig)
	aiming.rig = rig
	launching.attach(_camera, room if room.is_built() else null)
	HubShipped.warm()  # Read while the scene is built, not on the opening's first frame (#2262).


## Called on the end screen's restart press. When `session` ended the run,
## moves the run on, opens the hub and returns true; the caller then waits for
## `update` instead of restarting. False, changing nothing, otherwise, and also
## when the hub's data cannot be read, so the next run flies at once as before.
func open_after(p_level_start: LevelStart, session: LocalSession) -> bool:
	if p_level_start.coop_flown != null:
		if CoopNextLevel.of(p_level_start.coop_flown) != null:
			_bank_coop(p_level_start, session)  # On to the run's next level (#2391).
			return false
		return _home_from_coop(p_level_start, session)
	if p_level_start.run != null and p_level_start.run.suspended:
		p_level_start.run.suspended = false
		level_start = p_level_start
		return open_for(p_level_start.run)
	if not HubOpening.ends_run(p_level_start, session):
		return false
	level_start = p_level_start
	var config: HubConfig = HubShipped.config()
	if config.error != "":
		print("%s the hub cannot open, flying the next run: %s" % [LOG_PREFIX, config.error])
		return false
	level_start.source = RunLevelEnd.after_session(level_start.run, session)
	return open_for(level_start.run, config)


## The co-op level's end brings the pilot home (#2297): its escape is banked
## into this pilot's own profile and saved (COOP-5), whether or not the base can
## open (#3102), the game is left and the base opens on the run as it was.
func _home_from_coop(p_level_start: LevelStart, session: LocalSession) -> bool:
	var flight: CoopFlight = p_level_start.coop_flown
	_bank_coop(p_level_start, session)
	p_level_start.coop_flown = null
	var flown: RunWiring = p_level_start.run
	var back: CoopRejoin = CoopRejoin.after(flight, 0.0)  # Read before the game closes (#2393).
	flight.stop()
	if flown == null or not open_for(flown):
		return false
	if flight.end_reason != "":
		print("%s co-op level ended early: %s" % [LOG_PREFIX, flight.end_reason])
		coop.show_ended(flight.end_reason, coop_words.key())
		coop.offer_rejoin(back)
	return true


## Banks and counts the co-op level's end in this pilot's own profile (COOP-5, #2997): on the
## way home, and after each escape that goes on to the run's next level
## (#2391). The profile is saved here, once, because the base may not open after it (#3102).
func _bank_coop(p_level_start: LevelStart, session: LocalSession) -> void:
	var flight: CoopFlight = p_level_start.coop_flown
	level_start = p_level_start
	var flown: RunWiring = p_level_start.run
	if flown == null or flown.profile == null or flown.roles == null:
		return
	var agreed: Sim = flight.agreed_sim()
	var problem: String = CoopRunStats.end_level(flight, flown, agreed if agreed != null else session.sim)
	if problem != "":
		print("%s co-op banking: %s" % [LOG_PREFIX, problem])
	coop_words.follow(flight)  # Before the game closes (#3208).
	run = flown  # A base that never opened knows no run to save yet.
	save_profile()


## Opens the hub on `p_run`'s profile, crew roles and fitting, with the hub
## file's `config` (the shipped one when not given). False, with a logged
## line, when the hub file is rejected.
func open_for(p_run: RunWiring, config: HubConfig = null) -> bool:
	if config == null:
		config = HubShipped.config()
	if config.error != "":
		print("%s the hub cannot open: %s" % [LOG_PREFIX, config.error])
		return false
	run = p_run
	var model: HubModel = HubOpening.model_for(run, config, components_dir)
	fitting = model.fitting
	text = HubText.new(model)
	if coop == null:
		coop = CoopStation.new(coop_ship, LanListener.new())
		coop.microphone.permission = microphone
		coop.gathers = true  # Launch brings the team here first (#3295).
		coop.use_room_server(RoomServerSettings.load_file())  # Room codes, when a server is named (#2297).
	text.outside["coop"] = coop  # The Co-op station's rows (#2297).
	text.outside[HubDock.STATION] = dock  # The hatch's (#3294).
	dock.coop = coop
	coop.cards.use(base_card, run.roles, model.tree)  # What a teammate's visit shows (#3292).
	if room != null:
		room.seat_crew(CrewRoster.roles_of(run.profile), CrewRoster.ranks_of(run.profile))  # One figure per rescued miner (#1769).
	if stories != null:
		stories.open(run.profile, run.roles)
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
	_actions[HubStickRepeat.LEAVE] = AimHand.leave_held(values, hand)  # B or the other trigger leaves (#2528).
	_actions = walking.mask(_actions, hop, stations)  # A turn never steps a station (#1774).
	walking.take(values)
	return DevMenuWiring.neutral(values)


## Once per frame with the panel's and room's place `head_point` and the frame's
## `seconds` (closed, it only runs the fade in). True on the frame a resume, or a
## launch whose fade out is dark, passes: saved, closed, and the caller flies the
## run's level. The panel and the fades hold still while the session is paused.
func update(paused: bool, head_point: Transform3D, seconds: float = 0.0) -> bool:
	save_if_due()
	if stations != null and is_open():
		stations.build_on()  # The stations' pictures, over the arrival fade's frames (#1567).
	walking.step(hop, stations, seconds, paused or launching.is_launching() or launching.holding() or visit.changing()
		or not is_open())
	# A launch's fade out only darkens: a hop or a visit's change under it holds its cover.
	var cover_seconds: float = 0.0 if paused or launching.is_launching() else seconds
	launching.cover = visit.advance(self, cover_seconds) if is_open() else 0.0
	if hop != null and is_open():
		launching.cover = maxf(launching.cover, hop.follow(stations, cover_seconds))
	var due: bool = launching.advance(0.0 if paused else seconds, stations != null and stations.opening())
	if not is_open():
		return false
	if due:
		launch()
		return true
	panel.transform = head_point
	step_coop(0.0 if paused else seconds)
	if room != null:
		HubHop.hang(hop, room, head_point)  # Only a recentre or a hop moves the room.
		if not room.visible:
			room.show_for(_camera)  # Placed first, so it never shows a frame at the rig origin.
	if paused or _actions.is_empty() or launching.is_launching() or launching.holding() or visit.changing():
		# Not pressed, leaving, docking or on the way to another base.
		tell_story(null, 0.0, false)
		return false
	var before: Dictionary = HubSoundTable.state(stations) if stations != null else {}
	tell_story(_point() if stations != null else null, seconds, true)
	var result: Dictionary = stations.update(_actions) if stations != null else panel.update(_actions)
	if sounds != null:
		sounds.hear(before, result, seconds)
	if result.is_empty() or str(result["reason"]) != "":
		return false
	match str((result["pressed"] as Dictionary).get("action", "")):
		HubText.ACTION_CRAFT:
			_save_due = true  # On the next frame, paused or not (`save_if_due`, #2585).
		HubText.ACTION_FIT, HubText.ACTION_MOVE, HubText.ACTION_STRIP:
			save_fitting()
		HubText.ACTION_LAUNCH:
			launching.start()  # `launch` runs once the view is dark.
		HubDoor.ACTION_FLY:
			if text != null and not text.model.launch_asking:  # A door card launches, unless a waiting run made it ask (#2546).
				launching.start()
		HubText.ACTION_RESUME:
			return resume_run()
	return false


## The launch row: saves, discards a waiting run, starts a new run after a
## suspend, and closes; the caller flies the run's current level.
func launch() -> void:
	save_profile()
	save_fitting()
	if level_start != null and level_start.coop != null:
		close()  # The co-op level is no level of the run: the run waits as it is.
		print("%s launching a co-op level from the hub" % LOG_PREFIX)
		return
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


## Hands the stations the aiming hand's ray in the room's space; a controller
## that is not tracked points at nothing. Returns that aim, or null when there
## is none or it means a station.
func _point() -> Variant:
	var held: Dictionary = aiming.pose()
	if not bool(held["tracked"]) or room == null:
		return null
	var aim: Transform3D = room.transform.affine_inverse() * (held["aim"] as Transform3D)
	return aim if stations.point(aim.origin, -aim.basis.z) == "" else null
