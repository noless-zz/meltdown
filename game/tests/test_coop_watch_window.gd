extends RefCounted

## What the m5 `coop_watch_frames` step flies and how it counts (#3199, PRF-2, PRF-9,
## ARC-2): the flight, the games of both seats, the picture's own time and the pictures
## read back.

const RUN_SEED: int = 99
const TICKS: int = 240
const NEAR_MS: float = 0.0001


static func _flight(seat: String) -> CoopWatchFlight:
	var flight: CoopWatchFlight = CoopWatchFlight.new(RUN_SEED, CoopWatchWindow.own_ship(seat))
	if flight.error == "":
		flight.record(TICKS, TICKS)
	return flight


func test_both_seats_fly_the_flight_as_it_was_worked_out() -> String:
	for seat: String in CoopWatchWindow.SEATS:
		var flight: CoopWatchFlight = _flight(seat)
		if flight.error != "" or flight.robots_left() == 0:
			return "%s: %s, %d robots" % [seat, flight.error, flight.robots_left()]
		var start: Vector3 = AcceptanceCoopHost.header_of(flight.replay).run().ships[CoopWatchFrames.WATCHED].position
		if start.distance_to(flight.place(CoopWatchFrames.WATCHED)) < 10.0:
			return "%s: the watched ship only got from %s to %s" % [seat, start, flight.place(CoopWatchFrames.WATCHED)]
		var window: CoopWatchWindow = CoopWatchWindow.new(seat, 1)
		var game: HostedCoop = window.open(flight.replay)
		if game == null:
			return "%s: %s" % [seat, window.problem]
		var place: Vector3 = Vector3.INF
		for tick: int in TICKS * 2:
			game.tick()
			if game.client.sim.tick == TICKS:
				place = game.client.sim.ships[CoopWatchFrames.WATCHED].position
				break
			OS.delay_usec(200)
		var out: bool = game.client.own_ship == CoopWatchWindow.own_ship(seat) and game.client.sim.ships[game.client.own_ship].escaped
		window.close()
		if window.problem != "" or not out:
			return "%s: %s, out %s" % [seat, window.problem, out]
		if place != flight.place(CoopWatchFrames.WATCHED):
			return "%s: the game has the ship at %s, not %s" % [seat, place, flight.place(CoopWatchFrames.WATCHED)]
	return ""


func test_the_stand_in_hosts_work_is_timed() -> String:
	var window: CoopWatchWindow = CoopWatchWindow.new(CoopWatchWindow.JOINER, 1)
	var game: CoopJoinedGame = window.open(_flight(CoopWatchWindow.JOINER).replay) as CoopJoinedGame
	if game == null:
		return window.problem
	for tick: int in 30:
		game.tick()
	var usec: int = game.hosting_usec
	if usec <= 0:
		window.close()
		return "the host's end took no time"
	# A frame's CPU time is read in the next one, so the host's of the frame before goes with it.
	window.stand_in_ms()
	game.hosting_usec += 3000
	var early: float = window.stand_in_ms()
	var found: float = window.stand_in_ms()
	var after: float = window.stand_in_ms()
	window.close()
	return "" if early == usec / 1000.0 and found == 3.0 and after == 0.0 else "3 ms of work were taken out as %s, %s, %s" % [
		early, found, after]


func test_the_pictures_time_is_read_from_its_own_marks_and_put_into_the_frame() -> String:
	var picture: AcceptancePictureTimes = AcceptancePictureTimes.new()
	var cpu: Dictionary[String, int] = {"vp_begin_7": 1000, "vp_end_7": 1500, "vp_begin_8": 0, "vp_end_8": 9000}
	var gpu: Dictionary[String, int] = {"vp_begin_7": 2000000, "vp_end_7": 5000000, "vp_begin_8": 0, "vp_end_8": 9000000}
	var spent: Vector2 = picture.take(7, cpu, gpu)
	if not spent.is_equal_approx(Vector2(0.5, 3.0)):
		return "read %s" % spent
	if picture.take(9, cpu, gpu) != Vector2.ZERO or picture.cpu_ms.size() != 1 or picture.gpu_ms.size() != 1:
		return "a frame without the picture counts: %s, %s" % [picture.cpu_ms, picture.gpu_ms]
	var times: AcceptanceCpuGpuTimes = AcceptanceCpuGpuTimes.new()
	times.add(5.0, 6.0)
	AcceptancePictureTimes.add_to(times, Vector2i(0, 0), spent - Vector2(2.0, 0.0))
	AcceptancePictureTimes.add_to(times, Vector2i(1, 1), spent)  # A frame with no reading of its own.
	if absf(times.cpu_ms[0] - 3.5) > NEAR_MS or absf(times.gpu_ms[0] - 9.0) > NEAR_MS:
		return "the frame has %s and %s ms" % [times.cpu_ms, times.gpu_ms]
	var numbers: Dictionary = {}
	picture.report(numbers)
	return "" if numbers.get("picture_gpu_mean_ms") == 3.0 else "reported %s" % numbers


static func _image(color: Color) -> Image:
	var image: Image = Image.create_empty(128, 72, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func test_a_picture_that_flickers_or_goes_black_is_noticed() -> String:
	var grey: Color = Color(0.2, 0.2, 0.2)
	var cases: Array[Array] = [
		# colours, pictures drawn by then, every, words of the problem
		[[grey, grey, Color.RED, Color.RED], [1, 1, 2, 2], 2, ""],
		[[grey, Color.RED, Color.BLUE], [1, 2, 3], 1, ""],
		[[grey, Color.BLACK, grey], [1, 1, 2], 2, "black"],
		[[grey, Color.RED], [1, 1], 2, "changed"],
		[[grey, Color.RED], [1, 2], 2, "no picture was kept"],
	]
	for case: Array in cases:
		var held: CoopWatchHeld = CoopWatchHeld.new()
		for index: int in (case[0] as Array).size():
			held.add(_image(case[0][index]), case[1][index])
		var found: String = held.problem(case[2])
		if (case[3] == "") != (found == "") or (case[3] != "" and not found.contains(case[3])):
			return "%s gave \"%s\"" % [case, found]
	return ""
