extends RefCounted

## Other co-op ships are heard from where they are (#2742, AUD-1, MP-1,
## MP-10): each has its own engine that fades with distance, its wall and hit
## sounds play at that ship from the agreed game, and the local pilot's own
## engine bursts on its own afterburner only, whatever its ship number.

const WALL: SimEvent.Kind = SimEvent.Kind.WALL_IMPACT
const BURST: SimEvent.Kind = SimEvent.Kind.AFTERBURNER_STARTED


## Three ships in a box: ship 0 (the host) 10 m ahead, ship 1 (the joiner) at
## the origin, ship 2 to the right.
static func _ships() -> Array[ShipState]:
	var sim: Sim = Sim.new(3, 3, BoxBounds.new(Vector3(-20, -20, -40), Vector3(20, 20, 20)))
	sim.set_start_pose(0, Vector3(0, 0, -10), Basis.IDENTITY)
	sim.set_start_pose(1, Vector3.ZERO, Basis.IDENTITY)
	sim.set_start_pose(2, Vector3(6, 0, 0), Basis.IDENTITY)
	var copies: Array[ShipState] = []
	for ship: ShipState in sim.ships:
		copies.append(SessionSnapshots.ship(ship))
	return copies


func test_a_hosts_wall_hit_sounds_at_the_host_on_a_joiners_headset() -> String:
	var ships: Array[ShipState] = _ships()
	var numbers: Array[int] = [0, 2]
	var others: Array[ShipState] = [ships[0], ships[2]]
	var fleet: Array[ShipState] = ShotShips.build(1, Transform3D.IDENTITY, ships[1], numbers, others, others,
		1.0).ships
	if fleet.size() != 3 or fleet[0] != ships[0] or fleet[1] != ships[1] or fleet[2] != ships[2]:
		return "the ships are not at their numbers"
	var hit: SimEvent = SimEvent.new(WALL, 0, 5.0, Vector3(0, 0, 1))
	var cues: Array[SoundCueHit] = SoundCueEvents.new().feed([hit] as Array[SimEvent], [] as Array[Projectile], fleet)
	var at: Vector3 = cues[0].position
	if at.distance_to(ships[0].position) > SoundCueEvents.WALL_OFFSET_M + 0.01:
		return "the host's wall hit sounds %.1f m from the host" % at.distance_to(ships[0].position)
	var own: SimEvent = SimEvent.new(WALL, 1, 5.0, Vector3(0, 0, 1))
	at = SoundCueEvents.new().feed([own] as Array[SimEvent], [] as Array[Projectile], fleet)[0].position
	if at.distance_to(ships[1].position) > SoundCueEvents.WALL_OFFSET_M + 0.01:
		return "the joiner's own wall hit sounds %.1f m from the joiner" % at.distance_to(ships[1].position)
	return ""


func test_hosted_co_op_hears_other_ships_bodies_from_the_agreed_game() -> String:
	var guessed: SimEvent = SimEvent.new(WALL, 0, 3.0, Vector3.UP)
	var own: SimEvent = SimEvent.new(WALL, 1, 3.0, Vector3.UP)
	var robot: SimEvent = SimEvent.new(SimEvent.Kind.ROBOT_HIT, 0, 1.0, Vector3.FORWARD)
	var agreed: SimEvent = SimEvent.new(WALL, 0, 4.0, Vector3.UP)
	var frame: Array[SimEvent] = [guessed, own, robot]
	var heard: Array[SimEvent] = ShipSoundFeed.events_of(frame, 1, [agreed] as Array[SimEvent], true)
	var want: Array[SimEvent] = [own, robot, agreed]
	if heard != want:
		return "hosted co-op heard %d events, not own, robot and agreed" % heard.size()
	if ShipSoundFeed.events_of(frame, 1, [] as Array[SimEvent], false) != frame:
		return "a solo game's events were changed"
	return ""


func test_the_agreed_game_keeps_only_other_ships_body_events() -> String:
	var others: NetOthers = NetOthers.new()
	var events: Array[SimEvent] = [SimEvent.new(WALL, 0), SimEvent.new(WALL, 1), SimEvent.new(BURST, 2),
		SimEvent.new(SimEvent.Kind.ROBOT_HIT, 0), SimEvent.new(SimEvent.Kind.SHIP_HIT, 2)]
	others.hear(events, 1)
	var heard: Array[SimEvent] = others.take_heard()
	var want: Array[SimEvent] = [events[0], events[2], events[4]]
	if heard != want:
		return "kept %d events, not ship 0's wall hit, ship 2's burst and ship 2's robot hit" % heard.size()
	if not others.take_heard().is_empty():
		return "the heard events were not taken"
	for tick: int in NetOthers.HEARD_LIMIT + 10:
		others.hear([SimEvent.new(WALL, 0)] as Array[SimEvent], 1)
	if others.take_heard().size() != NetOthers.HEARD_LIMIT:
		return "events nobody took grew past the limit"
	return ""


func test_a_joiners_own_engine_bursts_on_its_own_afterburner_only() -> String:
	var ships: Array[ShipState] = _ships()
	var engine: EngineSound = EngineSound.new()
	engine.ship = 1
	var result: String = ""
	engine.follow(ships[1], ships[1], Transform3D.IDENTITY, [SimEvent.new(BURST, 0)] as Array[SimEvent], true, 0.1)
	if engine.bursts != 0:
		result = "the joiner's engine burst on the host's afterburner"
	engine.follow(ships[1], ships[1], Transform3D.IDENTITY, [SimEvent.new(BURST, 1)] as Array[SimEvent], true, 0.1)
	if result == "" and engine.bursts != 1:
		result = "the joiner's engine did not burst on its own afterburner"
	engine.free()
	return result


func test_each_other_ship_has_its_own_engine_heard_from_afar() -> String:
	var ships: Array[ShipState] = _ships()
	var engines: OtherEngines = OtherEngines.new()
	var others: Array[ShipState] = [ships[0], ships[2]]
	var numbers: Array[int] = [0, 2]
	engines.follow(others, others, numbers, 1.0, [SimEvent.new(BURST, 2)] as Array[SimEvent], true, 0.1)
	var result: String = _engine_problem(engines.engines(), ships)
	if result == "":
		var gone: ShipState = SessionSnapshots.ship(ships[2])
		gone.escaped = true
		var after: Array[ShipState] = [ships[0], gone]
		for frame: int in 60:
			engines.follow(after, after, numbers, 1.0, [] as Array[SimEvent], true, 1.0 / 60.0)
		var list: Array[EngineSound] = engines.engines()
		if not list[0].mix.sounding() or list[1].mix.sounding():
			result = "after ship 2 escaped: ship 0 sounding %s, ship 2 sounding %s" % [list[0].mix.sounding(),
				list[1].mix.sounding()]
	engines.free()
	return result


static func _engine_problem(list: Array[EngineSound], ships: Array[ShipState]) -> String:
	if list.size() != 2:
		return "%d engines for two other ships" % list.size()
	if list[0].ship != 0 or list[1].ship != 2:
		return "the engines belong to ships %d and %d" % [list[0].ship, list[1].ship]
	if list[0].bursts != 0 or list[1].bursts != 1:
		return "bursts %d and %d; only ship 2 boosted" % [list[0].bursts, list[1].bursts]
	if list[0].position.distance_to(ships[0].position) > 0.01:
		return "ship 0's engine is not at ship 0"
	var idle: AudioStreamPlayer3D = list[1].player("idle")
	var table: EngineSoundTable = list[1].table
	if idle.attenuation_model != AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE \
			or idle.unit_size != table.others_unit_size_m or idle.max_distance != table.others_max_distance_m:
		return "another ship's engine does not fade with distance"
	return ""


func test_the_engine_file_says_how_other_engines_fade() -> String:
	var shipped: EngineSoundTable = EngineSoundTable.load_file()
	if shipped.error != "" or shipped.others_max_distance_m <= shipped.others_unit_size_m:
		return "the shipped engine file: %s" % shipped.error
	var text: String = FileAccess.get_file_as_string(EngineSoundTable.DEFAULT_FILE)
	var data: Dictionary = JSON.parse_string(text)
	data["others"] = {"unit_size_m": 10.0, "max_distance_m": 5.0}
	if EngineSoundTable.parse(JSON.stringify(data)).error == "":
		return "an engine file whose others fade out before they start was read"
	data.erase("others")
	if EngineSoundTable.parse(JSON.stringify(data)).error != "":
		return "an engine file without others was refused"
	return ""


## A robot's shot that hits a teammate (ship 0) on a joiner's headset (ship 1)
## sounds once, as SHIP_HIT at ship 0 from the agreed game: the prediction's
## own hit is not heard but still takes the bolt, so the bolt does not knock.
func test_a_teammates_robot_hit_sounds_once_at_the_teammate() -> String:
	var host: ShipState = ShipState.new()
	host.position = Vector3(5, 0, 0)
	var joiner: ShipState = ShipState.new()
	var fleet: Array[ShipState] = [host, joiner]
	var cues: SoundCueEvents = SoundCueEvents.new()
	cues.feed([] as Array[SimEvent], [Projectile.new(Vector3(5, 0, -1), Vector3(0, 0, 30), -1, 20, 1.0)] as Array[Projectile],
		fleet)
	# The prediction hits ship 0 first; the agreed hit comes a round trip later.
	var predicted: SimEvent = SimEvent.new(SimEvent.Kind.SHIP_HIT, 0, 5.0, Vector3.BACK)
	var frame: Array[SimEvent] = [predicted]
	var early: Array[SoundCueHit] = cues.feed(ShipSoundFeed.events_of(frame, 1, [] as Array[SimEvent], true),
		[] as Array[Projectile], fleet, ShipSoundFeed.claims_of(frame, 1, true))
	if not early.is_empty():
		return "the predicted hit on the teammate sounded %s; the bolt that hit must not knock" % [early[0].cue]
	var agreed: SimEvent = SimEvent.new(SimEvent.Kind.SHIP_HIT, 0, 5.0, Vector3.BACK)
	var none: Array[SimEvent] = []
	var hits: Array[SoundCueHit] = cues.feed(ShipSoundFeed.events_of(none, 1, [agreed] as Array[SimEvent], true),
		[] as Array[Projectile], fleet, ShipSoundFeed.claims_of(none, 1, true))
	var names: Array[String] = []
	for hit: SoundCueHit in hits:
		names.append(hit.cue)
	var want: Array[String] = ["SHIP_HIT"]
	if names != want:
		return "the agreed hit on the teammate gave %s" % [names]
	var at: Vector3 = host.position - Vector3.BACK * SoundCueEvents.SHOT_FROM_M
	return "" if hits[0].position.is_equal_approx(at) else "the hit sounds at %s, not at ship 0 (%s)" % [hits[0].position, at]
