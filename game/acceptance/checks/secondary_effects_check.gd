extends RefCounted

## The `secondary_effects` check (#1683, CMB-1, AUD-1, GFX-2, ARC-3), lane-a's
## file under `acceptance/checks/`. It re-flies the step's replay tick by tick,
## draws its bolts with the shipped look and feeds the shipped cue events, all
## from copies, so the simulation is only read:
##
##     {"id": "secondary_effects", "replay": "res://acceptance/replays/secondary_fire.replay",
##      "checks": ["final_hash", "secondary_effects"], "expected_hash": 123}
##
## It passes when both secondaries were fired, every secondary shot was drawn
## with its own secondary's bolt mesh and sounded `SHOT_FIRED:<its secondary>`,
## never the primary's, both slots' shots were first drawn in the middle below
## the eye, never to a side of the nose (#3150), and the flight still ends on the step's pinned hash.
## It reports the first tick each secondary fired, for the step's screenshots,
## and where each slot's shots started.

const CHECK: String = "secondary_effects"
## A shot drawn this near its place, metres, is there.
const PLACE_EPSILON_M: float = 0.001
## A ship's secondary slots; the replay fires both.
const SLOT_COUNT: int = 2


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge(Replay.load_file(step.replay_path), step.expected_hash, measurements)


## The verdict on `replay` against `expected_hash` (`AcceptanceStep.NO_HASH`
## skips it), adding its measurements.
static func judge(replay: Replay, expected_hash: int, measurements: Dictionary) -> Array:
	if replay.error != "":
		return [AcceptanceReport.RESULT_FAIL, "the replay was refused: %s" % replay.error]
	var view: ProjectileView = ProjectileView.new()
	if view.look_error != "":
		view.free()
		return [AcceptanceReport.RESULT_FAIL, "the look was rejected: %s" % view.look_error]
	var flown: Dictionary = fly(replay, view)
	view.free()
	if flown.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the replay could not start: %s" % replay.run_error]
	measurements["secondary_shot_ticks"] = flown["shots"]
	measurements["first_fired_tick"] = flown["first_tick"]
	measurements["shot_starts_by_slot"] = flown["starts"]
	if expected_hash != AcceptanceStep.NO_HASH and flown["hash"] != expected_hash:
		return [AcceptanceReport.RESULT_FAIL, "drawn and sounded, the hash is %d, not %d"
			% [flown["hash"], expected_hash]]
	if not (flown["wrong"] as Array).is_empty():
		return [AcceptanceReport.RESULT_FAIL, "secondary shots shown wrongly: %s" % [flown["wrong"]]]
	var fired: Dictionary = flown["first_tick"]
	if fired.size() < 2:
		return [AcceptanceReport.RESULT_FAIL, "both secondaries must fire; fired %s" % [fired.keys()]]
	var starts: Dictionary = flown["starts"]
	for slot: int in SLOT_COUNT:
		if not starts.has(slot):
			return [AcceptanceReport.RESULT_FAIL, "no shot from secondary slot %d was seen to start" % (slot + 1)]
	return [AcceptanceReport.RESULT_PASS, "shots at ticks %s, each drawn and sounded as itself, from the middle"
		% [flown["shots"]]]


## Flies `replay`, showing its bolts in `view` and feeding cue events each
## tick. Returns the final hash (`hash`), the ticks of each secondary's shots (`shots`),
## the first tick each secondary fired (`first_tick`, 1 is the first tick),
## where each slot's last shot was first drawn from the ship's centre, in the
## ship's axes (`starts`, [x, y, z] by slot), and a note for each secondary shot
## drawn or sounded as another weapon or started elsewhere than in the middle (`wrong`); empty when the replay cannot start.
static func fly(replay: Replay, view: ProjectileView) -> Dictionary:
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return {}
	var cue_events: SoundCueEvents = SoundCueEvents.new()
	var copies: Dictionary[Projectile, Projectile] = {}
	var shots: Dictionary = {}
	var first_tick: Dictionary = {}
	var starts: Dictionary = {}
	var wrong: Array[String] = []
	var tick: int = 0
	for frame: Array in frames:
		tick += 1
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		var shown: Array[Projectile] = []
		var kept: Dictionary[Projectile, Projectile] = {}
		var fresh: Array[int] = []
		for projectile: Projectile in sim.projectiles:
			var copy: Projectile = copies.get(projectile, null)
			if copy == null:
				copy = Projectile.new(projectile.position, projectile.velocity, projectile.owner_index,
					projectile.ticks_left, projectile.damage)
				copy.slot = projectile.slot
				copy.secondary_slot = projectile.secondary_slot
				copy.blast_radius = projectile.blast_radius
				if copy.secondary_slot >= 0:
					fresh.append(shown.size())
			copy.position = projectile.position
			copy.velocity = projectile.velocity
			copy.ticks_left = projectile.ticks_left
			kept[projectile] = copy
			shown.append(copy)
		copies = kept
		var poses: Array[Transform3D] = []
		for ship: ShipState in sim.ships:
			poses.append(Transform3D(ship.orientation, ship.position))
		view.set_scene(sim.ships, sim.robots, sim.walls)
		view.show_projectiles(shown, 1.0, poses)
		var cues: Array[String] = []
		for hit: SoundCueHit in cue_events.feed([], shown, sim.ships):
			cues.append(hit.cue)
		for index: int in fresh:
			var copy: Projectile = shown[index]
			var id: String = sim.ships[copy.owner_index].secondary.ids[copy.secondary_slot]
			if not shots.has(id):
				shots[id] = []
				first_tick[id] = tick
			(shots[id] as Array).append(tick)
			if view.bolt(index).mesh != view.meshes.head(id):
				wrong.append("tick %d: %s drawn with another mesh" % [tick, id])
			var start: Vector3 = poses[copy.owner_index].basis.inverse() * (view.bolt(index).position - copy.position)
			starts[copy.secondary_slot] = [start.x, start.y, start.z]
			if absf(start.x) > PLACE_EPSILON_M or start.y >= 0.0 \
					or start.distance_to(view.muzzles.secondary_point()) > PLACE_EPSILON_M:
				wrong.append("tick %d: slot %d: %s starts at %s, not in the middle below the eye"
					% [tick, copy.secondary_slot + 1, id, start])
			if not cues.has(SoundCueTable.shot_cue(id)):
				wrong.append("tick %d: %s not sounded, cues %s" % [tick, id, cues])
	return {"hash": sim.state_hash(), "shots": shots, "first_tick": first_tick,
		"starts": starts, "wrong": wrong}
