extends RefCounted

## The dedicated server's options and the co-op start (MP-1, MP-3, #2292): the
## options are read or refused with a one-line reason, and a one-ship header is
## widened to every player's ship without changing ship 0.


func _parse(words: Array[String]) -> ServerOptions:
	return ServerOptions.parse(PackedStringArray(words))


func test_only_host_asks_for_the_server() -> String:
	if ServerOptions.requested(PackedStringArray(["--seed=3"])):
		return "--seed alone asked for the server"
	if not ServerOptions.requested(PackedStringArray(["--port", "9", "--host"])):
		return "--host was not seen"
	return ""


func test_both_spellings_are_read() -> String:
	var spaced: ServerOptions = _parse(["--host", "--port", "25000", "--seed", "7", "--players", "3"])
	var joined: ServerOptions = _parse(["--players=3", "--host", "--seed=7", "--port=25000"])
	for options: ServerOptions in [spaced, joined]:
		if options.error != "":
			return "refused: %s" % options.error
		if options.port != 25000 or options.level_seed != 7 or options.players != 3:
			return "read port %d, seed %d, players %d" % [options.port, options.level_seed, options.players]
	return ""


func test_host_alone_takes_the_defaults() -> String:
	var options: ServerOptions = _parse(["--host"])
	if options.error != "":
		return "refused: %s" % options.error
	if options.port != ServerOptions.DEFAULT_PORT or options.level_seed != ServerOptions.DEFAULT_SEED \
			or options.players != ServerOptions.DEFAULT_PLAYERS:
		return "defaults not taken: %d %d %d" % [options.port, options.level_seed, options.players]
	return ""


func test_bad_options_are_refused_with_one_line_naming_them() -> String:
	var cases: Dictionary[String, Array] = {
		"--port must be from 1 to 65535, not 0": ["--host", "--port", "0"],
		"--port must be from 1 to 65535, not 70000": ["--host", "--port=70000"],
		"--players must be from 1 to 4, not 5": ["--host", "--players", "5"],
		"--players must be from 1 to 4, not 0": ["--host", "--players=0"],
		"--seed must not be negative, not -2": ["--host", "--seed", "-2"],
		"--seed needs a whole number, not \"abc\"": ["--host", "--seed", "abc"],
		"--port needs a whole number, not \"\"": ["--host", "--port"],
		"--players is given twice": ["--host", "--players", "2", "--players=3"],
		"--host is given twice": ["--host", "--host"],
		"unknown option --prot": ["--host", "--prot", "7"],
		"unknown option --host=yes": ["--host=yes"],
		"--host or --rooms is missing": ["--port", "25000"],
	}
	for reason: String in cases:
		var words: Array[String] = []
		words.assign(cases[reason])
		var options: ServerOptions = _parse(words)
		if not options.error.begins_with(reason):
			return "%s: expected \"%s\", got \"%s\"" % [words, reason, options.error]
		if options.error.contains("\n"):
			return "%s: the reason is more than one line" % [words]
	return ""


func test_rooms_mode_has_its_own_port_and_limit() -> String:
	var rooms: ServerOptions = _parse(["--rooms"])
	if rooms.error != "" or not rooms.rooms:
		return "--rooms refused: %s" % rooms.error
	if rooms.port != ServerOptions.DEFAULT_ROOMS_PORT or rooms.max_rooms != RoomRegistry.DEFAULT_MAX_ROOMS:
		return "--rooms defaults: port %d, max rooms %d" % [rooms.port, rooms.max_rooms]
	var set: ServerOptions = _parse(["--rooms", "--port=25001", "--max-rooms", "12"])
	if set.error != "" or set.port != 25001 or set.max_rooms != 12:
		return "--rooms values: %s, port %d, max rooms %d" % [set.error, set.port, set.max_rooms]
	if _parse(["--host"]).rooms:
		return "--host read as --rooms"
	var cases: Dictionary[String, Array] = {
		"--host and --rooms are two servers": ["--host", "--rooms"],
		"--seed is not an option of --rooms": ["--rooms", "--seed", "3"],
		"--players is not an option of --rooms": ["--rooms", "--players=2"],
		"--max-rooms is not an option of --host": ["--host", "--max-rooms", "5"],
		"--max-rooms must be from 1 to 1000, not 0": ["--rooms", "--max-rooms", "0"],
	}
	for reason: String in cases:
		var words: Array[String] = []
		words.assign(cases[reason])
		if not _parse(words).error.begins_with(reason):
			return "%s: expected \"%s\", got \"%s\"" % [words, reason, _parse(words).error]
	return ""


func _one_ship_header() -> Replay:
	var header: Replay = Replay.new(5, 1)
	header.set_box(Vector3i(-20000, -20000, -20000), Vector3i(20000, 20000, 20000))
	header.set_start_pose(0, Vector3(1.0, 2.0, 3.0), Vector3(1.0, 0.0, 0.0))
	return header


func test_the_header_gets_a_ship_per_player_around_the_first() -> String:
	var source: Replay = _one_ship_header()
	var header: Replay = CoopStart.header(source, 4)
	if header == null:
		return "a header for 4 players was refused"
	if header.ship_count != 4 or source.ship_count != 1:
		return "ship counts %d and %d" % [header.ship_count, source.ship_count]
	var sim: Sim = header.run()
	if sim == null or sim.ships.size() != 4:
		return "the header did not run with 4 ships: %s" % header.run_error
	var first: Vector3 = sim.ships[0].position
	if not first.is_equal_approx(Vector3(1.0, 2.0, 3.0)):
		return "ship 0 moved to %s" % first
	# Facing +x, the ship's right is +z: one ship each side along it and one above.
	var expected: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, 2.5), Vector3(0, 0, -2.5), Vector3(0, 2.5, 0)]
	for ship: int in 4:
		var placed: ShipState = sim.ships[ship]
		if not placed.position.is_equal_approx(first + expected[ship]):
			return "ship %d starts at %s" % [ship, placed.position]
		if not placed.orientation.is_equal_approx(sim.ships[0].orientation):
			return "ship %d faces another way" % ship
	return ""


func test_one_player_and_the_source_hash_are_unchanged() -> String:
	var source: Replay = _one_ship_header()
	var header: Replay = CoopStart.header(source, 1)
	if header == null or header.run().state_hash() != source.run().state_hash():
		return "a one-player header differs from its source"
	return ""


func test_a_header_with_ticks_or_ships_is_refused() -> String:
	var ticked: Replay = _one_ship_header()
	var one: Array[ShipInput] = [ShipInput.new()]
	ticked.add_tick(one)
	if CoopStart.header(ticked, 2) != null:
		return "a header with ticks was widened"
	if CoopStart.header(Replay.new(5, 2), 3) != null:
		return "a two-ship header was widened"
	if CoopStart.header(_one_ship_header(), 0) != null:
		return "zero players were accepted"
	if CoopStart.header(_one_ship_header(), ServerOptions.MAX_PLAYERS + 1) != null:
		return "more ships than there are places were accepted"
	return ""
