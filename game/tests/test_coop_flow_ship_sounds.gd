extends RefCounted

## The co-op flow checker's see-and-hear flow for #2742 (MP-10, MP-1, AUD-1):
## a host and a joiner over 127.0.0.1, each with its own `HostedCoop` flown by
## its own `LocalSession`, as each headset flies, in a box 30 m deep. Both
## pilots ram the far wall, 8 m apart, firing all the way. Each headset's sound
## runs as the scene runs it: `CombatSound.update_music` and then `feed`, as
## `CombatWiring` calls them.
##
## Seen: once the first agreed tick is in, every frame on both headsets holds
## the other ship at its agreed position. Heard, on each headset: the other
## ship's wall hits and shots are placed at the other ship, the pilot's own
## engine belongs to its own ship (1 on the joiner), and an engine follows the
## other ship and pushes. Before #2742 the joiner heard the host's wall hits at
## its own ship, its engine burst on the host's afterburner, and the other
## ship had no engine.

const SEED: int = 2742
const DEFAULT_SHIP: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons/"
const ROOM_MIN_MM: Vector3i = Vector3i(-12000, -10000, -30000)
const ROOM_MAX_MM: Vector3i = Vector3i(12000, 10000, 5000)
const FORWARD_Q: Vector3i = Vector3i(0, 0, -1000)
## The two start points, far enough apart that a cue at one is not near the other.
const STARTS: Array[Vector3] = [Vector3(-4, 0, 0), Vector3(4, 0, 0)]
const MOST_FRAMES: int = 1500
const CONNECT_TRIES: int = 3000
## A wall hit cue sits `SoundCueEvents.WALL_OFFSET_M` into the wall; this is the slack beyond it.
const SLACK_M: float = 1.0
## A shot is first seen within a tick's flight of the muzzle.
const SHOT_NEAR_M: float = 3.0


## Full thrust ahead, firing the primary guns, every tick.
class Ram extends ShipInputSource:
	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 0, -1000), Vector3i.ZERO, false, false, true)


## One headset: its session, its sound as the scene runs it, and what it heard
## of the other ship.
class Headset:
	var label: String = ""
	var coop: HostedCoop = null
	var session: LocalSession = null
	var world: Node3D = Node3D.new()
	var sound: CombatSound = CombatSound.new()
	var seen_frames: int = 0
	var other_walls: int = 0
	var other_shots: int = 0
	var engine_pushed: bool = false

	func _init(p_label: String, p_coop: HostedCoop) -> void:
		label = p_label
		coop = p_coop
		sound.attach(world)

	func stop() -> void:
		world.free()


static func _header() -> Replay:
	var header: Replay = Replay.new(SEED, 2)
	header.set_box(ROOM_MIN_MM, ROOM_MAX_MM)
	for ship: int in STARTS.size():
		header.set_start_pose(ship, STARTS[ship], Vector3(0, 0, -1))
	var loadout: ShipLoadout = ShipTuning.parse_json(FileAccess.get_file_as_string(DEFAULT_SHIP)).loadout
	var texts: Dictionary = {}
	for id: String in loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	loadout.resolve(texts)
	header.loadout = loadout
	return header


func test_each_headset_sees_the_other_ship_and_hears_it_there() -> String:
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var problem: String = host.open(_header(), Ram.new(), "127.0.0.1")
	if problem == "":
		problem = joiner.join(_header(), Ram.new(), "127.0.0.1", host.port())
	var sides: Array[Headset] = [Headset.new("host", host), Headset.new("joiner", joiner)]
	if problem == "":
		problem = _fly(sides)
	for side: Headset in sides:
		side.stop()
	joiner.stop()
	host.stop()
	return problem


func _fly(sides: Array[Headset]) -> String:
	var host: HostedCoop = sides[0].coop
	var joiner: HostedCoop = sides[1].coop
	for tries: int in CONNECT_TRIES:
		host.tick()
		joiner.tick()
		if joiner.client.own_ship >= 0 and not host.waiting() and not joiner.waiting():
			break
		OS.delay_msec(1)
	if joiner.client.own_ship < 0 or host.waiting() or joiner.waiting():
		return "the game never started: %s %s" % [host.problems(), joiner.problems()]
	for side: Headset in sides:
		side.session = LocalSession.new()
		side.session.fly_hosted(side.coop)
	if sides[1].session.own_ship != 1:
		return "the joiner flies ship %d, the test needs ship 1" % sides[1].session.own_ship
	for frame: int in MOST_FRAMES:
		for side: Headset in sides:
			side.session.advance(ShipState.TICK_DT)
			side.sound.update_music(side.session, false, ShipState.TICK_DT)
			side.sound.feed(side.session)
			var problem: String = _hear(side)
			if problem != "":
				return problem
		OS.delay_msec(1)
		if sides.all(func(side: Headset) -> bool: return _done(side)):
			return ""
	for side: Headset in sides:
		if not _done(side):
			return "the %s heard %d wall hits and %d shots of the other ship, engine pushing %s, after %d frames seen" % [
				side.label, side.other_walls, side.other_shots, side.engine_pushed, side.seen_frames]
	return ""


static func _done(side: Headset) -> bool:
	return side.other_walls > 0 and side.other_shots > 0 and side.engine_pushed and side.seen_frames >= 120


## What `side`'s frame showed and played of the other ship; why it was wrong, or "".
static func _hear(side: Headset) -> String:
	var own: int = side.session.own_ship
	var other: int = 1 - own
	var current: Array[ShipState] = side.session.current_others()
	if current.is_empty():
		return "the %s lost the other ship after %d frames" % [side.label, side.seen_frames] if side.seen_frames > 0 else ""
	var agreed: ShipState = side.coop.client.sim.ships[other]
	var want: Array[int] = [other]
	if side.session.hosted.others.ships != want or current[0].position != agreed.position:
		return "the %s does not hold ship %d at its agreed position" % [side.label, other]
	side.seen_frames += 1
	if side.sound.music.engine.ship != own:
		return "the %s's own engine belongs to ship %d" % [side.label, side.sound.music.engine.ship]
	var engines: Array[EngineSound] = side.sound.music.other_engines.engines()
	if engines.size() != 1 or engines[0].ship != other:
		return "the %s has %d other engines, the first for ship %s" % [side.label, engines.size(),
			engines[0].ship if not engines.is_empty() else -1]
	if engines[0].mix.thrust_sounding():
		side.engine_pushed = true
	var at: Vector3 = side.sound.ships.fleet[other].position
	var mine: Vector3 = side.session.current_ship().position
	for hit: SoundCueHit in side.sound.sound_cues.last_hits:
		if hit.cue == "WALL_IMPACT" and hit.position.distance_to(at) <= SoundCueEvents.WALL_OFFSET_M + SLACK_M:
			side.other_walls += 1
		elif hit.cue == "WALL_IMPACT" and hit.position.distance_to(mine) > SoundCueEvents.WALL_OFFSET_M + SLACK_M:
			return "the %s placed a wall hit %.1f m from its own ship and %.1f m from the other" % [side.label,
				hit.position.distance_to(mine), hit.position.distance_to(at)]
		if hit.cue.begins_with("SHOT_FIRED") and hit.position.distance_to(at) <= SHOT_NEAR_M:
			side.other_shots += 1
	return ""
