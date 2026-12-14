extends RefCounted

## A co-op client's own shots look and sound as in solo play (#2396, from
## the first co-op headset run). The client's predicted sim is copied
## afresh from the agreed sim on every replay, so its projectiles are new
## objects every tick; the session must still hand the view one copy per
## bolt for its whole flight, or every bolt flashes, sparks and sounds as a
## new shot and an ended one on every tick (`ProjectileMatch`).

const LEVEL_SEED: int = 2392
const TICKS: int = 180
const TIME_LIMIT_MSEC: int = 30000


## Fires the primary on every tick and holds still.
class Gunner:
	extends ShipInputSource

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true)


func test_a_bolt_keeps_its_copy_when_a_replay_makes_a_new_object() -> String:
	var shot: Projectile = Projectile.new(Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -60.0))
	shot.ticks_left = 50
	var copies: Dictionary[Projectile, Projectile] = SessionSnapshots.projectiles([shot] as Array[Projectile], {}, true)
	var kept: Projectile = copies[shot]
	# The replay's copy of the same bolt, one tick on.
	var replayed: Projectile = Projectile.new(Vector3(0.0, 0.0, -3.0), Vector3(0.0, 0.0, -60.0))
	replayed.ticks_left = 49
	# A second shot from the same slot, a tick behind it.
	var fresh: Projectile = Projectile.new(Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -60.0))
	fresh.ticks_left = 50
	var next: Dictionary[Projectile, Projectile] = SessionSnapshots.projectiles(
		[replayed, fresh] as Array[Projectile], copies, true)
	if next[replayed] != kept:
		return "the replayed bolt got a new copy, so it would flash and sound as a new shot"
	if next[fresh] == kept:
		return "the new shot took the old bolt's copy"
	if kept.position != replayed.position:
		return "the kept copy was not refreshed"
	var solo: Dictionary[Projectile, Projectile] = SessionSnapshots.projectiles(
		[replayed] as Array[Projectile], copies)
	return "" if solo[replayed] != kept else "without rematch a new object should be a new copy, as before"


func test_a_firing_coop_client_sees_one_copy_per_shot() -> String:
	var problem: Array[String] = []
	var header: Replay = CoopStart.header(ServerMain.header_for(LEVEL_SEED, 1, problem), 2)
	if header == null:
		return "no co-op header: %s" % [problem]
	var coop: HostedCoop = HostedCoop.new()
	var idle: Array[ShipInputSource] = [ShipInputSource.new()]
	var why: String = coop.start(header, Gunner.new(), idle)
	if why == "":
		why = _count(coop)
	coop.stop()
	return why


func _count(coop: HostedCoop) -> String:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	var copies: Dictionary[Projectile, Projectile] = {}
	var plain: Dictionary[Projectile, Projectile] = {}
	var drawn: Dictionary[Projectile, bool] = {}
	var plain_new: int = 0
	var fired: Dictionary[Projectile, bool] = {}
	while coop.sim().tick < TICKS:
		if Time.get_ticks_msec() > deadline:
			return "%d ticks did not finish in time" % TICKS
		if not coop.tick():
			OS.delay_usec(200)
			continue
		copies = SessionSnapshots.projectiles(coop.sim().projectiles, copies, true)
		for copy: Projectile in copies.values():
			if copy.owner_index == 0:
				drawn[copy] = true
		var before: Dictionary[Projectile, Projectile] = plain
		plain = SessionSnapshots.projectiles(coop.sim().projectiles, plain)
		for projectile: Projectile in plain:
			plain_new += 0 if before.has(projectile) else 1
		for projectile: Projectile in coop.host.sim.projectiles:
			if projectile.owner_index == 0:
				fired[projectile] = true
	if coop.problems() != "":
		return coop.problems()
	if fired.size() < 3:
		return "ship 0 fired only %d shots on the host; the test needs a ship that fires" % fired.size()
	# The prediction runs a few ticks ahead of the host: one shot more at most.
	if drawn.size() > fired.size() + 1:
		return "%d bolt copies for %d shots: replays still look like new shots" % [drawn.size(), fired.size()]
	if plain_new <= drawn.size() * 10:
		return "matching by object alone made %d copies against %d: the test no longer shows the replays" % [
				plain_new, drawn.size()]
	return ""
