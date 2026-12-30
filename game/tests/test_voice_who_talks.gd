extends RefCounted

## Who is shown as talking in a co-op game (#3272, MP-9, MP-10, MP-2). The flow runs
## three pilots over 127.0.0.1 (`CoopOutFirstFlight`) and looks from pilot 1's headset:
## one talks, then two, then none, then one of them is muted.

const SETTLE_FRAMES: int = 40
const TICK_MSEC: float = 1000.0 / 60.0


## Pilot 1's voice and view in a game of three.
class Headset extends RefCounted:
	var flight: CoopOutFirstFlight = CoopOutFirstFlight.new()
	var world: Node3D = Node3D.new()
	var ships_view: OtherShipsView = OtherShipsView.new()
	var voice: VoiceWiring = VoiceWiring.new()
	var tone: Array[PackedByteArray] = VoiceTone.frames(50)
	var now: float = 5.0
	var _frames: int = 0

	func start() -> String:
		world.add_child(ships_view)
		ships_view.crew = true
		voice.attach(world, VoiceMicPermission.new(func() -> bool: return false, func() -> bool: return false), world)
		voice.clock = func() -> float: return now
		var problem: String = flight.start()
		flight.pilots[0].sim = null  # Stays, and leaves the reactor alone.
		return problem

	## Flies `frames` with the pilots of `talkers`, ship numbers, talking at a real rate.
	func fly(frames: int, talkers: Array[int]) -> void:
		for frame: int in frames:
			_frames += 1
			now += TICK_MSEC / 1000.0
			for game: HostedCoop in flight.games:
				if talkers.has(game.client.own_ship) and _frames % 6 != 0:  # 50 a second.
					game.client.speak(tone[_frames % tone.size()])
			flight.frame()
			draw()

	## The scene's part of a frame, in `MainFrame`'s order.
	func draw() -> void:
		var session: LocalSession = flight.sessions[0]
		if session.hosted != null:
			ships_view.show_ships(session.previous_others(), session.current_others(), session.interpolation_fraction)
		voice.update(session)

	func marks() -> Array[String]:
		var found: Array[String] = []
		for index: int in ships_view.models().size():
			found.append(ships_view.crew_of(index).mark().talking)
		return found

	func stop() -> void:
		flight.stop()
		world.free()


func _in_game(judge: Callable) -> String:
	var headset: Headset = Headset.new()
	var problem: String = headset.start()
	if problem == "":
		problem = judge.call(headset)
	headset.stop()
	return problem


## "" when `headset` names `names` and marks the two others as `marks`.
static func _shows(headset: Headset, names: Array[String], marks: Array[String], when: String) -> String:
	var texts: Array[String] = headset.voice.who.sign.texts()
	return "" if texts == names and headset.marks() == marks else "%s the names are %s and the marks %s" % [
		when, texts, headset.marks()]


func test_one_talks_then_two_then_none_then_one_is_muted() -> String:
	return _in_game(func(headset: Headset) -> String:
		headset.fly(10, [])
		var hashes: int = headset.flight.games[0].client.hash_checks
		var problem: String = _shows(headset, [], ["", ""], "with nobody talking")
		if problem == "":
			headset.fly(SETTLE_FRAMES, [1])
			problem = _shows(headset, ["Pilot 2"], ["heard", ""], "with pilot 2 talking")
		if problem == "":
			headset.fly(SETTLE_FRAMES, [1, 2])
			problem = _shows(headset, ["Pilot 2", "Pilot 3"], ["heard", "heard"], "with both talking")
		if problem == "":
			headset.fly(18, [])
			problem = _shows(headset, ["Pilot 2", "Pilot 3"], ["heard", "heard"], "0.3 s after the last word")
		if problem == "":
			headset.fly(SETTLE_FRAMES, [])
			problem = _shows(headset, [], ["", ""], "a second after the last word")
		if problem == "":
			headset.fly(SETTLE_FRAMES, [1, 2])
			headset.voice.mute(1, true)
			headset.draw()
			problem = _shows(headset, ["Pilot 3"], ["", "heard"], "on the frame of the mute")
		if problem == "":
			headset.fly(SETTLE_FRAMES, [1, 2])
			problem = _shows(headset, ["Pilot 3"], ["", "heard"], "with pilot 2 muted")
		if problem == "":
			headset.voice.mute(1, false)
			headset.fly(SETTLE_FRAMES, [1])
			problem = _shows(headset, ["Pilot 2"], ["heard", ""], "after the unmute")
		var client: NetClient = headset.flight.games[0].client
		if problem == "" and (not client.desyncs.is_empty() or client.hash_checks <= hashes):
			problem = "%d hashes matched, %s" % [client.hash_checks, client.desyncs]
		return problem)


## The next game may give a ship's model to another pilot.
func test_the_end_of_the_game_takes_names_and_marks_away_at_once() -> String:
	return _in_game(func(headset: Headset) -> String:
		headset.fly(SETTLE_FRAMES, [1])
		var problem: String = _shows(headset, ["Pilot 2"], ["heard", ""], "with pilot 2 talking")
		var ended: HostedCoop = headset.flight.sessions[0].hosted
		headset.flight.sessions[0].hosted = null
		headset.draw()
		headset.flight.sessions[0].hosted = ended
		return problem if problem != "" else _shows(headset, [], ["", ""], "after the game"))


## A voice stops at `VoiceSpeakers.MAX_DISTANCE` from the pilot, or from the teammate
## they watch once they are out, as the ears are there (#3200).
func test_a_pilot_too_far_away_is_named_and_told_apart() -> String:
	return _in_game(func(headset: Headset) -> String:
		headset.fly(SETTLE_FRAMES, [2])
		var session: LocalSession = headset.flight.sessions[0]
		var own: Vector3 = session.current_ship().position
		var problem: String = ""
		for step: Array in [[VoiceSpeakers.MAX_DISTANCE - 1.0, "Pilot 3", "heard"],
				[VoiceSpeakers.MAX_DISTANCE + 1.0, "Pilot 3, too far", "too_far"]]:
			for drawn: Array[ShipState] in [session.previous_others(), session.current_others()]:
				drawn[1].position = own + Vector3.FORWARD * step[0]
			headset.voice.update(session)
			if problem == "":
				problem = _shows(headset, [step[1]] as Array[String], ["", step[2]] as Array[String], "%.0f m away" % step[0])
		var picture: Camera3D = Camera3D.new()
		WatchEye.watch_from(picture)
		WatchEye.hear_from(2, headset.voice.places[2], Transform3D.IDENTITY)
		headset.voice.update(session)
		if problem == "":
			problem = _shows(headset, ["Pilot 3"], ["", "heard"], "while pilot 3 is watched")
		WatchEye.release(picture)
		picture.free()
		return problem)
