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
const DRONE: String = "res://data/robots/drone.json"
const ROBOT_WEAPON_DIR: String = "res://data/robot_weapons/"
## In front of the host (-4, 0, 0), nearer it than the joiner, so it shoots the host.
const DRONE_AT_MM: Vector3i = Vector3i(-4000, 0, -8000)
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


## The level: the box, the two start points, the fitted guns and, with
## `drone`, a drone 8 m in front of the host, facing it.
static func _header(drone: bool = false) -> Replay:
	var header: Replay = Replay.new(SEED, 2)
	if drone:
		var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
		var weapon: WeaponDef = WeaponDef.parse_json(FileAccess.get_file_as_string(ROBOT_WEAPON_DIR + def.weapon + ".json"))
		header.robots.append(RobotSpawn.new(def, DRONE_AT_MM, Vector3i(0, 0, 1000), weapon))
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


## #2922 review: the drone shoots the host while both ships hold still. On
## the joiner's headset each frame the prediction hits ship 0 (the host), the
## bolt that hit is taken silently, so nothing knocks as a BOLT_IMPACT at the
## host; the agreed hit, a round trip later, sounds once as SHIP_HIT there.
## Fails if `CombatSound.feed` stops passing `ShipSoundFeed.cue_claims` on, or
## `SoundCueEvents.feed` ignores them.
func test_a_robots_hit_on_the_host_sounds_once_on_the_joiners_headset() -> String:
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var problem: String = host.open(_header(true), ShipInputSource.new(), "127.0.0.1")
	if problem == "":
		problem = joiner.join(_header(true), ShipInputSource.new(), "127.0.0.1", host.port())
	var sides: Array[Headset] = [Headset.new("host", host), Headset.new("joiner", joiner)]
	if problem == "":
		problem = _start(sides)
	if problem == "":
		problem = _robot_hits(sides)
	for side: Headset in sides:
		side.stop()
	joiner.stop()
	host.stop()
	return problem


## Flies both headsets until the joiner has heard the host hit; why the hit
## was heard wrong or never, or "".
static func _robot_hits(sides: Array[Headset]) -> String:
	var ear: Headset = sides[1]
	var predicted: int = 0
	var heard: int = 0
	for frame: int in MOST_FRAMES:
		for side: Headset in sides:
			side.session.advance(ShipState.TICK_DT)
			side.sound.update_music(side.session, false, ShipState.TICK_DT)
			side.sound.feed(side.session)
		var hit_now: bool = ear.session.frame_events().any(
			func(event: SimEvent) -> bool: return event.kind == SimEvent.Kind.SHIP_HIT and event.ship == 0)
		var at: Vector3 = ear.sound.ships.fleet[0].position
		for hit: SoundCueHit in ear.sound.sound_cues.last_hits:
			var near: float = hit.position.distance_to(at)
			if hit.cue == "BOLT_IMPACT" and hit_now and near <= SoundCueEvents.SHOT_FROM_M + SLACK_M:
				return "the bolt that hit the host knocked %.1f m from it as well as the hit" % near
			if hit.cue == "SHIP_HIT" and near <= SoundCueEvents.SHOT_FROM_M + SLACK_M:
				heard += 1
		predicted += 1 if hit_now else 0
		if predicted > 0 and heard > 0:
			return ""
		OS.delay_msec(1)
	return "after %d frames the joiner's prediction hit the host %d times and %d SHIP_HIT cues sounded there" % [
		MOST_FRAMES, predicted, heard]


func _fly(sides: Array[Headset]) -> String:
	var problem: String = _start(sides)
	if problem != "":
		return problem
	for frame: int in MOST_FRAMES:
		for side: Headset in sides:
			side.session.advance(ShipState.TICK_DT)
			side.sound.update_music(side.session, false, ShipState.TICK_DT)
			side.sound.feed(side.session)
			var wrong: String = _hear(side)
			if wrong != "":
				return wrong
		OS.delay_msec(1)
		if sides.all(func(side: Headset) -> bool: return _done(side)):
			return ""
	for side: Headset in sides:
		if not _done(side):
			return "the %s heard %d wall hits and %d shots of the other ship, engine pushing %s, after %d frames seen" % [
				side.label, side.other_walls, side.other_shots, side.engine_pushed, side.seen_frames]
	return ""


## Connects the two headsets and gives each its session; why not, or "".
static func _start(sides: Array[Headset]) -> String:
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
	var guess: ShipState = side.session.sim.ships[other]
	var want: Array[int] = [other]
	if side.session.hosted.others.ships != want \
			or current[0].position.distance_to(guess.position) > OtherShipGlide.DEFAULTS["at_once_m"]:
		return "the %s does not hold ship %d near where the game guesses it" % [side.label, other]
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
