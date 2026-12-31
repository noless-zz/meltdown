extends RefCounted

## What a co-op pilot who is out hears (#3200, AUD-1, MP-2, MP-9), over 127.0.0.1: from
## the moment the control room shows a ship the mine is heard from it, and however the
## watching ends the ears are on the pilot's head on that same frame. Their own ship is
## silent meanwhile. The seat's frame, then the sounds', as in `MainFrame`.

const Watch: GDScript = preload("res://tests/test_coop_watch.gd")
const Lost: GDScript = preload("res://tests/test_coop_watch_lost.gd")


## The seat's ears and sounds.
class Hearing extends RefCounted:
	var seat: CoopWatchSeat
	var sound: CombatSound = CombatSound.new()
	var camera: Camera3D = Camera3D.new()

	func _init(p_seat: CoopWatchSeat) -> void:
		seat = p_seat
		camera.name = "Camera"
		seat.rig.add_child(camera)
		HeadListener.attach_to(camera)
		sound.attach(seat.world)

	## The sounds' part of a frame. Empty, or how the ears and the room disagree.
	func frame() -> String:
		sound.update_music(seat.session, false, ShipState.TICK_DT)
		sound.feed(seat.session)
		var shown: bool = seat.watch.room != null and seat.watch.room.visible
		if away() != shown:
			return "the room shows: %s, the ears are away: %s" % [shown, away()]
		var quieter: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(RoomReverb.MINE_BUS))
		return "" if (quieter < 0.0) == shown else "the room shows: %s, the mine plays at %.1f dB" % [shown, quieter]

	func away() -> bool:
		return HeadListener.on(camera).top_level

	func off_m(at: Vector3) -> float:
		return HeadListener.on(camera).transform.origin.distance_to(at)


## Flies `watching` until `done` is true; "" then, or what was wrong on the way.
static func _until(watching: RefCounted, hearing: Hearing, done: Callable, values: Dictionary = {}) -> String:
	for waited: int in Watch.MOST_FRAMES:
		watching.frame(values if waited == 0 else {})
		var problem: String = hearing.frame()
		if problem != "" or done.call():
			return problem
	return "it never came to that"


static func _watch(judge: Callable) -> String:
	var watching: RefCounted = Watch.Watching.new()
	var problem: String = watching.start()
	if problem == "":
		var hearing: Hearing = Hearing.new(watching.seat)
		problem = judge.call(watching, hearing)
	watching.stop()
	RoomReverb.quieten_mine(0.0)
	return problem


func test_the_ears_go_to_each_watched_ship_and_come_back_with_the_level() -> String:
	return _watch(func(watching: RefCounted, hearing: Hearing) -> String:
		var watch: CoopWatchWiring = watching.seat.watch
		var in_room: Callable = func() -> bool: return watch.fade.room >= 1.0
		var problem: String = _until(watching, hearing, in_room)
		if problem != "":
			return "as the room came: " + problem
		if hearing.off_m(watching.model(1).position) > 0.001:
			return "the ears are %.2f m from ship 1" % hearing.off_m(watching.model(1).position)
		problem = _until(watching, hearing, func() -> bool: return watch.watched == 2, {"right_stick": Vector2(0, 1)})
		watching.frame()
		hearing.frame()
		if problem != "" or hearing.off_m(watching.model(2).position) > 0.001:
			return "with ship 2 on the screen the ears are %.2f m from it %s" % [
				hearing.off_m(watching.model(2).position), problem]
		problem = _until(watching, hearing, func() -> bool: return not watch.fade.up(), Watch.A)
		if problem != "" or hearing.away():
			return "back at the words: " + problem
		problem = _until(watching, hearing, in_room, Watch.A)
		if problem != "":
			return "back in the room: " + problem
		for player: int in [1, 2]:
			watching.flight.pilots[player].leaves = true
		problem = _until(watching, hearing, func() -> bool: return watching.seat.destroyed.escape.screen.visible)
		return "" if problem == "" and not hearing.away() else "at the level's end: " + problem)


func test_a_quiet_host_the_base_and_another_level_give_the_ears_back() -> String:
	return _watch(func(watching: RefCounted, hearing: Hearing) -> String:
		var seat: CoopWatchSeat = watching.seat
		var in_room: Callable = func() -> bool: return seat.watch.fade.room >= 1.0
		var problem: String = _until(watching, hearing, in_room)
		if problem != "":
			return "as the room came: " + problem
		seat.flight = CoopFlight.new()
		seat.flight.end_reason = "quiet"
		problem = _until(watching, hearing, func() -> bool: return not seat.watch.fade.up())
		seat.flight = null
		if problem == "":
			problem = _until(watching, hearing, in_room)
		if problem != "":
			return "with a quiet host: " + problem
		seat.watch.update(seat.world, seat.session, null, seat.destroyed, seat.ships_view, Transform3D.IDENTITY, true,
			false, ShipState.TICK_DT)
		problem = hearing.frame()
		if problem != "" or hearing.away():
			return "at the base: " + problem
		problem = _until(watching, hearing, in_room)
		if problem != "":
			return "the room did not come again: " + problem
		seat.session = LocalSession.new(1)
		seat.frame()
		problem = hearing.frame()
		return "" if problem == "" and not hearing.away() else "on another level: " + problem)


func test_a_pilot_towed_home_hears_their_own_ship_again_at_once() -> String:
	var flight: CoopLostPilotFlight = CoopLostPilotFlight.new()
	var problem: String = flight.start(1)
	if problem != "":
		flight.stop()
		return problem
	var seat: CoopWatchSeat = CoopWatchSeat.new(flight.sessions[1], flight.screens[1])
	var hearing: Hearing = Hearing.new(seat)
	var watched: bool = false
	for waited: int in Lost.MOST_FRAMES:
		var lost: bool = flight.agreed(1).ships[1].is_destroyed()
		if watched and not lost:
			break
		var press: bool = lost and not seat.watch.fade.wanted and seat.destroyed.screen.prompt_visible()
		Lost._frame(flight, seat, Lost.A if press else {})
		problem = hearing.frame()
		watched = watched or hearing.away()
		if problem == "" and hearing.away() and hearing.sound.music.engine.mix.sounding():
			problem = "the engine of the lost ship hums on"
		if problem != "":
			break
	if problem == "" and (not watched or hearing.away() or flight.agreed(1).ships[1].is_destroyed()):
		problem = "watched: %s, the ears still away: %s" % [watched, hearing.away()]
	seat.free_nodes()
	flight.stop()
	RoomReverb.quieten_mine(0.0)
	return problem


func test_the_pilots_own_ship_is_silent_and_the_watched_one_is_not_felt() -> String:
	return _watch(func(watching: RefCounted, hearing: Hearing) -> String:
		var seat: CoopWatchSeat = watching.seat
		for waited: int in 60:
			watching.frame()
			hearing.frame()
		if seat.watch.fade.up() or hearing.sound.music.engine.mix.sounding():
			return "the engine hums while the pilot reads that they are out"
		var problem: String = _until(watching, hearing, func() -> bool: return seat.watch.fade.room >= 1.0)
		if problem != "":
			return problem
		if hearing.sound.music.engine.mix.sounding():
			return "the engine of the ship that is out still hums"
		if not hearing.sound.music.other_engines.engines()[0].mix.sounding():
			return "the watched ship's engine is silent"
		var ship: ShipState = seat.session.current_ship()
		if not ship.escaped:
			return "the pilot's ship is not out"
		var tones: int = seat.destroyed.hull_warning.requested
		ship.hull = ship.max_hull * 0.05
		seat.destroyed.update(seat.session, ShipState.TICK_DT, seat.recentre, false)
		if seat.destroyed.hull_warning.requested != tones:
			return "the low-hull tone sounds for a ship that is out"
		var pulses: Array[String] = []
		var haptics: HitHaptics = HitHaptics.load_shipped()
		haptics.request_hook = func(hand: String, _pulse: Dictionary) -> void: pulses.append(hand)
		var events: Array[SimEvent] = [SimEvent.new(SimEvent.Kind.SHIP_HIT, 1, 9.0, Vector3.RIGHT),
			SimEvent.new(SimEvent.Kind.WALL_IMPACT, 1, 9.0, Vector3.RIGHT)]
		CombatHitCues.feed(events, ship, seat.session.own_ship, false, null, haptics)
		return "" if pulses.is_empty() else "the watched ship's hits are felt: %s" % [pulses])


func test_a_teammate_who_is_out_too_is_heard_close_by() -> String:
	return _watch(func(watching: RefCounted, hearing: Hearing) -> String:
		var seat: CoopWatchSeat = watching.seat
		var voice: VoiceWiring = VoiceWiring.new()
		voice.update(seat.session)
		var own_places: Dictionary[int, Vector3] = voice.places.duplicate()
		var problem: String = _until(watching, hearing, func() -> bool: return seat.watch.fade.room >= 1.0)
		if problem != "":
			return problem
		for player: int in [1, 2]:
			if watching.flight.games[player].client.own_ship == 1:
				watching.flight.pilots[player].leaves = true
		problem = _until(watching, hearing, func() -> bool: return seat.watch.watched == 2)
		if problem != "":
			return problem
		voice.update(seat.session)
		if voice.places[1] != WatchEye.heard_at(Vector3.ZERO) or voice.places[1].distance_to(own_places[1]) < 0.1:
			return "the voice of the pilot who is out comes from %s" % voice.places[1]
		if not voice.on_radio.is_empty():
			return "the watcher hears ships %s on the radio" % [voice.on_radio]
		if voice.places[2].distance_to(watching.model(2).position) > 0.001:
			return "the watched pilot's voice does not come from their ship"
		return "")
