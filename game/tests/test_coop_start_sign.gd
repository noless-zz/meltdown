extends RefCounted

## While a co-op level waits for a player, everyone reads why (#3010, MP-1, MP-8,
## CMF-8). Three pilots over 127.0.0.1, the third slow to load: the host's
## cockpit names them, the second pilot's says it waits for the team, on level 1
## and on level 2, and both signs go on the tick the game starts.

const RUN_SEED: int = 3010
const FRAME_MSEC: int = 16
const SLOW_MSEC: int = 2000
const HOST_WORDS: String = "Waiting for Pilot 3"
const TEAM_WORDS: String = "Waiting for the team"
const LEFT_WORDS: String = "Going on without Pilot 3"


## A team whose third pilot's headset is loading for the first `SLOW_MSEC` of
## level 1, and whose first two have the scene's wiring and its sign.
class SlowTeam:
	extends CoopTeamFlights

	var now_msec: int = 0
	var slow_until_msec: int = 0
	var rigs: Array[Node3D] = []
	var wirings: Array[CoopAwayWiring] = []
	## What each sign showed, without repeats, and the first fault seen.
	var read: Array[PackedStringArray] = [[], []]
	var fault: String = ""
	var _waited_from: Array[int] = [-1, -1]
	var _seen: Array[CoopFlight] = [null, null]

	func _init() -> void:
		for pilot: int in 2:
			var wiring: CoopAwayWiring = CoopAwayWiring.new()
			wiring.clock = func() -> int: return now_msec
			rigs.append(Node3D.new())
			wiring.attach(rigs[pilot])
			wirings.append(wiring)

	func tick() -> void:
		now_msec += FRAME_MSEC
		if flights[0] != null and slow_until_msec == 0:
			slow_until_msec = now_msec + SLOW_MSEC
			idle.append(2)
		elif slow_until_msec > 0 and now_msec >= slow_until_msec and flights[2] == null:
			idle.erase(2)
		super.tick()
		for pilot: int in 2:
			_look(pilot)

	func shown(pilot: int) -> String:
		var sign: HostWaitSign = wirings[pilot].wait_sign
		return sign.text() if sign.visible else ""

	func forget() -> void:
		read = [[], []]

	func close() -> void:
		stop()
		for wiring: CoopAwayWiring in wirings:
			wiring.overlay.free()
		for rig: Node3D in rigs:
			rig.free()
		# The clocks hold the team, which holds them.
		wirings.clear()

	func _look(pilot: int) -> void:
		var flight: CoopFlight = flights[pilot]
		wirings[pilot].update(null, flight)
		if flight != _seen[pilot]:
			_seen[pilot] = flight
			_waited_from[pilot] = -1
		var words: String = shown(pilot)
		if words != "" and not read[pilot].has(words):
			read[pilot].append(words)
		var waits: bool = flight != null and flight.coop != null and flight.coop.waiting()
		if waits and _waited_from[pilot] < 0:
			_waited_from[pilot] = now_msec
		var due: bool = waits and now_msec - _waited_from[pilot] >= 500
		if words.begins_with("Waiting") != due and fault == "":
			fault = "pilot %d read '%s' at %d ms, waiting %s since %d" % [pilot + 1, words, now_msec, waits,
				_waited_from[pilot]]


func test_everyone_reads_who_is_missing_on_level_one_and_on_level_two() -> String:
	var team: SlowTeam = SlowTeam.new()
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = _expect(team, [HOST_WORDS], [TEAM_WORDS])
	if problem == "":
		problem = _wait_on_level_two(team)
	if problem == "":
		problem = team.bring(2)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = _expect(team, [HOST_WORDS], [TEAM_WORDS])
	team.close()
	return problem


func test_the_host_reads_once_who_was_left_behind() -> String:
	var team: SlowTeam = SlowTeam.new()
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = _wait_on_level_two(team)
	if problem == "":
		team.forget()
		var handoff: CoopHandoff = team.flights[0].coop.handoff
		handoff.arrive_msec = handoff.waited_msec + 500  # Not the shipped 30 s, which would only slow the suite.
		team.idle.append(2)
		problem = team.fly_in_step(1)
	var frames: int = 0
	while problem == "" and team.shown(0) == LEFT_WORDS and frames < 1000:
		team.tick()
		frames += 1
	if problem == "" and (frames * FRAME_MSEC < 3500 or frames * FRAME_MSEC > 4100):
		problem = "the host read who was left behind for %d ms more" % (frames * FRAME_MSEC)
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "" and team.shown(0) != "":
		problem = "the host reads '%s' again" % team.shown(0)
	if problem == "":
		problem = _expect(team, [HOST_WORDS, LEFT_WORDS], [TEAM_WORDS])
	team.close()
	return problem


## A pilot who dropped on level 1 is not waited for: only the slow one is named.
func test_a_pilot_gone_before_is_not_named() -> String:
	var team: SlowTeam = SlowTeam.new()
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = team.drop(2)
	team.forget()
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		for frame: int in 1000 / FRAME_MSEC:
			team.tick()
		problem = team.bring(1)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "" and Array(team.read[0]) != ["Waiting for Pilot 2"]:
		problem = "the host read %s" % team.read[0]
	if problem == "":
		problem = team.fault
	team.close()
	return problem


func test_solo_an_ended_level_and_a_way_back_read_nothing() -> String:
	var wait: CoopStartSign = CoopStartSign.new()
	var ended: CoopFlight = _waiting_joiner()
	ended.end_reason = "the host's game never started"
	var back: CoopFlight = _waiting_joiner()
	back.rejoin = CoopRejoin.new()
	for flight: CoopFlight in [null, CoopFlight.new(), ended, back] as Array[CoopFlight]:
		for now_msec: int in [0, 5000]:
			if wait.words(flight, now_msec) != "":
				return "read '%s'" % wait.words(flight, now_msec)
	var waits: CoopFlight = _waiting_joiner()
	if wait.words(waits, 6000) != "" or wait.words(waits, 6499) != "":
		return "the words flash on a normal start"
	return "" if wait.words(waits, 6500) == TEAM_WORDS else "read '%s'" % wait.words(waits, 6500)


## The scene's own frame, on every preset: the sign in the cockpit, the view unmoved.
func test_the_scene_shows_it_in_the_cockpit_on_every_preset() -> String:
	var main: MainScene = (load("res://main.tscn") as PackedScene).instantiate() as MainScene
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var now: Array[int] = [0]  # A lambda copies a local; an array is shared.
	main.away.clock = func() -> int: return now[0]
	var camera: Node3D = main.get_node("XRRig/Camera") as Node3D
	var problem: String = ""
	for number: int in [1, 2, 3, 4]:
		main.set_comfort_preset(number)
		main.level_start.coop_flown = null
		main.advance_frame(ShipState.TICK_DT)
		var solo: bool = main.away.wait_sign.visible
		main.level_start.coop_flown = _waiting_joiner()
		main.advance_frame(ShipState.TICK_DT)
		var camera_at: Transform3D = camera.transform
		var rig_at: Transform3D = (main.get_node("XRRig") as Node3D).transform
		now[0] += 600
		main.advance_frame(ShipState.TICK_DT)
		var sign: HostWaitSign = main.away.wait_sign
		if solo or not sign.visible or sign.text() != TEAM_WORDS:
			problem = "preset %d: solo %s, shown %s '%s'" % [number, solo, sign.visible, sign.text()]
		elif camera.transform != camera_at or not (main.get_node("XRRig") as Node3D).transform.is_equal_approx(rig_at):
			problem = "preset %d: the view moved" % number
		if problem != "":
			break
	main.level_start.coop_flown = null
	main.free()
	return problem


func test_the_words_and_times_are_data_and_a_bad_file_is_refused() -> String:
	var shipped: String = FileAccess.get_file_as_string(CoopStartSign.FILE)
	if CoopStartSign.parse(shipped) != CoopStartSign.DEFAULTS:
		return "the shipped file reads %s" % CoopStartSign.parse(shipped)
	var bad: Array[String] = ["", "[]", "{}"]
	for change: Array in [["sign_msec", 0], ["sign_msec", true], ["left_msec", 1.5], ["left_msec", 60001],
			["host_text", "Waiting"], ["left_text", "Gone"], ["pilot_text", "Pilot"], ["team_text", " "],
			["team_text", "x".repeat(41)], ["team_text", 3], ["more", 1]]:
		var data: Dictionary = CoopStartSign.DEFAULTS.duplicate()
		data[change[0]] = change[1]
		bad.append(JSON.stringify(data))
	for text: String in bad:
		if not CoopStartSign.parse(text).is_empty():
			return "%s was accepted" % text
	return ""


## Everyone but pilot 3 comes to level 2, and waits there for a second.
func _wait_on_level_two(team: SlowTeam) -> String:
	team.forget()
	var problem: String = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(1)
	if problem != "":
		return problem
	for frame: int in 1000 / FRAME_MSEC:
		team.tick()
	if team.shown(0) != HOST_WORDS or team.shown(1) != TEAM_WORDS:
		return "on level 2 the host reads '%s', pilot 2 '%s'" % [team.shown(0), team.shown(1)]
	return ""


func _expect(team: SlowTeam, host: Array[String], joiner: Array[String]) -> String:
	if team.fault != "":
		return team.fault
	if Array(team.read[0]) != Array(host) or Array(team.read[1]) != Array(joiner):
		return "the host read %s, pilot 2 %s" % [team.read[0], team.read[1]]
	return ""


## A joiner's flight whose game has not started.
static func _waiting_joiner() -> CoopFlight:
	var flight: CoopFlight = CoopFlight.joining(CoopLaunch.new(1, 2, ["", ""] as Array[String]), "127.0.0.1", [])
	flight.coop = HostedCoop.new()
	return flight
