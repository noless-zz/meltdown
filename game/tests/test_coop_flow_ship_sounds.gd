extends RefCounted

## The co-op flow checker's see-and-hear flow for #2742 (MP-10, MP-1, AUD-1):
## a host and a joiner over 127.0.0.1, each with its own `HostedCoop`, in a
## box 30 m deep. The host rams the far wall; the joiner sits still and flies
## its headset's `LocalSession`, which hands `ShipSoundFeed` its frame.
##
## Seen: once the first agreed tick is in, every frame on both headsets holds
## the other ship, at its agreed position. Heard: on the joiner's headset the
## host's wall hits are placed at the host, not at the joiner, and the host's
## engine pushes. Before #2742 the joiner heard the host's wall hits at its
## own ship and the host's ship had no engine at all.

const SEED: int = 2742
const DEFAULT_SHIP: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons/"
const ROOM_MIN_MM: Vector3i = Vector3i(-10000, -10000, -30000)
const ROOM_MAX_MM: Vector3i = Vector3i(10000, 10000, 5000)
const FORWARD_Q: Vector3i = Vector3i(0, 0, -1000)
const MOST_FRAMES: int = 1500
const CONNECT_TRIES: int = 3000
## A wall hit cue sits `SoundCueEvents.WALL_OFFSET_M` into the wall; this is the slack beyond it.
const SLACK_M: float = 1.0


## Full thrust ahead, every tick.
class Ram extends ShipInputSource:
	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(FORWARD_Q)


static func _header() -> Replay:
	var header: Replay = Replay.new(SEED, 2)
	header.set_box(ROOM_MIN_MM, ROOM_MAX_MM)
	header.set_start_pose(0, Vector3.ZERO, Vector3(0, 0, -1))
	header.set_start_pose(1, Vector3(CoopStart.offset(1), 0, 0), Vector3(0, 0, -1))
	var loadout: ShipLoadout = ShipTuning.parse_json(FileAccess.get_file_as_string(DEFAULT_SHIP)).loadout
	var texts: Dictionary = {}
	for id: String in loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	loadout.resolve(texts)
	header.loadout = loadout
	return header


func test_a_joiner_sees_the_host_and_hears_its_wall_hits_at_the_host() -> String:
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var engines: OtherEngines = OtherEngines.new()
	var problem: String = host.open(_header(), Ram.new(), "127.0.0.1")
	if problem == "":
		problem = joiner.join(_header(), ShipInputSource.new(), "127.0.0.1", host.port())
	if problem == "":
		problem = _fly(host, joiner, engines)
	engines.free()
	joiner.stop()
	host.stop()
	return problem


func _fly(host: HostedCoop, joiner: HostedCoop, engines: OtherEngines) -> String:
	for tries: int in CONNECT_TRIES:
		host.tick()
		joiner.tick()
		if joiner.client.own_ship >= 0 and not host.waiting() and not joiner.waiting():
			break
		OS.delay_msec(1)
	if joiner.client.own_ship < 0 or host.waiting() or joiner.waiting():
		return "the game never started: %s %s" % [host.problems(), joiner.problems()]
	var session: LocalSession = LocalSession.new()
	session.fly_hosted(joiner)
	if session.own_ship != 1:
		return "the joiner flies ship %d, the test needs ship 1" % session.own_ship
	var feed: ShipSoundFeed = ShipSoundFeed.new()
	var placing: SoundCueEvents = SoundCueEvents.new()
	var seen_frames: int = 0
	var host_seen_frames: int = 0
	var host_hits: int = 0
	var pushed: bool = false
	for frame: int in MOST_FRAMES:
		host.tick()
		session.advance(ShipState.TICK_DT)
		OS.delay_msec(1)
		feed.take(session)
		engines.follow(feed.others_before, feed.others_now, feed.other_numbers, session.interpolation_fraction,
			feed.events, true, ShipState.TICK_DT)
		var seen: String = _seen(feed, joiner.client, 0, "joiner", seen_frames)
		if seen == "":
			seen = _seen_by_host(host, host_seen_frames)
		if seen != "":
			return seen
		if not feed.others_now.is_empty():
			seen_frames += 1
		if not host.others.current().is_empty():
			host_seen_frames += 1
		if not engines.engines().is_empty() and engines.engines()[0].mix.thrust_sounding():
			pushed = true
		for event: SimEvent in feed.cue_events():
			if event.kind != SimEvent.Kind.WALL_IMPACT:
				continue
			if event.ship != 0:
				return "a wall hit of ship %d reached the joiner, which sat still" % event.ship
			var at: Vector3 = placing.feed([event] as Array[SimEvent], [] as Array[Projectile], feed.fleet)[0].position
			var from_host: float = at.distance_to(feed.fleet[0].position)
			if from_host > SoundCueEvents.WALL_OFFSET_M + SLACK_M:
				return "the host's wall hit sounds %.1f m from the host, %.1f m from the joiner" % [from_host,
					at.distance_to(feed.fleet[1].position)]
			host_hits += 1
		if host_hits > 0 and pushed and seen_frames >= 120 and host_seen_frames >= 120:
			break
	if host_hits == 0:
		return "the joiner never heard the host's wall hit (%s)" % joiner.problems()
	if not pushed:
		return "the host's engine was never heard pushing on the joiner's headset"
	return ""


## Why `feed` does not hold ship `number` at its agreed position on `client`'s
## game, once it has (`seen_frames` > 0); "" when it does.
static func _seen(feed: ShipSoundFeed, client: NetClient, number: int, side: String, seen_frames: int) -> String:
	if feed.others_now.is_empty():
		return "the %s lost the other ship after %d frames" % [side, seen_frames] if seen_frames > 0 else ""
	var want: Array[int] = [number]
	if feed.other_numbers != want:
		return "the %s holds ships %s, not %d" % [side, feed.other_numbers, number]
	if feed.others_now[0].position != client.sim.ships[number].position:
		return "the %s draws ship %d %.2f m from its agreed position" % [side, number,
			feed.others_now[0].position.distance_to(client.sim.ships[number].position)]
	return ""


## The same on the host's headset, for the joiner's ship 1.
static func _seen_by_host(host: HostedCoop, seen_frames: int) -> String:
	var current: Array[ShipState] = host.others.current()
	if current.is_empty():
		return "the host lost the joiner's ship after %d frames" % seen_frames if seen_frames > 0 else ""
	var want: Array[int] = [1]
	if host.others.ships != want or current[0].position != host.client.sim.ships[1].position:
		return "the host does not hold the joiner's ship 1 at its agreed position"
	return ""
