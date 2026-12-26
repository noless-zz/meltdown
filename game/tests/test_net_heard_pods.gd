extends RefCounted

## What two pilots hear of a lost ship and its escape pod at 150 ms one way (#3106,
## COOP-3, AUD-1, MP-2). Ship 1 feints at the wall: the other headset guesses it
## lost, and the host takes that back. Nothing of that may be heard. Then it is
## really lost, and ship 0 tows its pod home: each of those sounds once on both
## headsets (the own ship's loss apart, which #2961 decides), soon after it happened
## and where the ship or pod is drawn. The flight and the scene's wiring are those of
## `test_net_drawn_pods.gd`.

const Drawn := preload("res://tests/test_net_drawn_pods.gd")
const Tow := preload("res://tests/test_coop_pods_tow.gd")
const MAX_FRAMES: int = 3000
const LOST: int = 1
const TOWER: int = 0
const CUES: Array[String] = ["SHIP_DESTROYED", "POD_EJECTED", "POD_TOWED", "SHIP_RESTORED"]
## A round trip, and the frames in which the ends poll and fly.
const LATEST_MSEC: int = 2 * Drawn.LATENCY_MSEC + 60
## A ship's sound is at the drawn ship. A pod taken in tow is on its way to its
## place behind the drawn tower on the frame it is heard, so it may be a step off.
const SHIP_OFF_M: float = 0.01
const POD_OFF_M: float = 1.0


## Leaves for the pod once there is one. One who left on a guess would bump into the
## ship that was not lost.
class SurePilot:
	extends ShipInputSource
	var guess: Sim = null
	var agreed: Sim = null

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new() if agreed == null or not agreed.pods.ejected[LOST] else Tow.TowPilot.steer(guess)


## One sound of `CUES` on one headset.
class Heard:
	extends RefCounted
	var cue: String = ""
	var msec: int = 0
	## From where the ship or pod it belongs to was drawn on that frame.
	var off_m: float = 0.0


class HeardSoak:
	extends "res://tests/test_net_drawn_pods.gd".PodSoak
	## Per headset, in order.
	var heard: Array[Array] = [[], []]
	## When each of `CUES` came true on the host, in link time.
	var happened: Dictionary[String, int] = {}

	func frame() -> bool:
		if not super():
			return false
		var pods: EscapePods = host.sim.pods
		if pods.ejected[LOST]:
			_note("SHIP_DESTROYED")
			_note("POD_EJECTED")
			if not pods.pods.is_empty() and pods.pods[0].towed_by >= 0:
				_note("POD_TOWED")
			if not host.sim.ships[LOST].is_destroyed():
				_note("SHIP_RESTORED")
		return true

	func _note(cue: String) -> void:
		if not happened.has(cue):
			happened[cue] = frames * FRAME_MSEC

	func _fly_tick(i: int) -> bool:
		var sound: CombatSound = seen[i].combat.sound
		var fed: int = sound.fed
		if not super(i):
			return false
		if sound.fed == fed:
			return true
		for hit: SoundCueHit in sound.sound_cues.last_hits:
			if not CUES.has(hit.cue):
				continue
			var one: Heard = Heard.new()
			one.cue = hit.cue
			one.msec = frames * FRAME_MSEC
			var place: Vector3 = sound.ships.fleet[LOST].position
			if hit.cue.begins_with("POD_"):
				place = seen[i].combat.pod_view.pod_position(LOST)
			one.off_m = hit.position.distance_to(place)
			heard[i].append(one)
		return true


func test_only_a_real_loss_is_heard_and_each_sound_of_it_once() -> String:
	var soak: HeardSoak = HeardSoak.new(0, Drawn.LINK_SEED, Drawn.LATENCY_MSEC, 0.0, true, 0, true)
	var tow: SurePilot = SurePilot.new()
	var feint: Drawn.FeintPilot = Drawn.FeintPilot.new()
	soak.players = 2
	soak.pilots = [tow, feint]
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty():
		tow.guess = soak.clients[TOWER].prediction.predicted
		tow.agreed = soak.clients[TOWER].sim
		feint.sim = soak.clients[LOST].sim
		if not soak.run_until(func() -> bool: return soak.happened.has("SHIP_RESTORED"), MAX_FRAMES):
			problem = "the pod was not brought home: %s %s" % [soak.happened, soak.error]
	if problem.is_empty():
		# Long enough for a sound that comes twice, or late, to be heard.
		soak.run_until(func() -> bool: return false, 60)
		problem = soak.check()
	for ship: int in 2:
		var lines: PackedStringArray = []
		for one: Heard in soak.heard[ship]:
			lines.append("%s at %d ms, %.2f m off" % [one.cue, one.msec, one.off_m])
		print("  ship %d heard: %s" % [ship, "; ".join(lines)])
		if problem.is_empty():
			problem = _judge(soak.heard[ship], soak.happened, ship)
			if not problem.is_empty():
				problem = "ship %d: %s" % [ship, problem]
	print("  on the host: %s; %d wrong losses guessed" % [soak.happened, soak.seen[TOWER].taken_back])
	if problem.is_empty() and soak.seen[TOWER].taken_back == 0:
		problem = "no guessed loss was taken back, so nothing was shown"
	soak.stop()
	return problem


static func _judge(heard: Array, happened: Dictionary[String, int], ship: int) -> String:
	var cues: Array[String] = []
	var expected: Array[String] = CUES.duplicate()
	var judged: Array[Heard] = []
	for one: Heard in heard:
		# The own ship's loss is heard as the ship flown ahead has it (#2961), so a wrong
		# guess of it may be heard too: only that it is heard at all is held here.
		if ship == LOST and one.cue == CUES[0]:
			expected.erase(CUES[0])
			continue
		judged.append(one)
		cues.append(one.cue)
	if ship == LOST and expected.has(CUES[0]):
		return "the own ship's loss was not heard"
	if cues != expected:
		return "heard %s, expected each of %s once" % [cues, expected]
	for one: Heard in judged:
		var after: int = one.msec - happened[one.cue]
		if after < 0 or after > LATEST_MSEC:
			return "%s was heard %d ms after it happened" % [one.cue, after]
		if one.off_m > (POD_OFF_M if one.cue.begins_with("POD_") else SHIP_OFF_M):
			return "%s was heard %.2f m from where it is drawn" % [one.cue, one.off_m]
	return ""


func test_a_pods_events_and_a_teammates_loss_are_taken_from_the_agreed_game() -> String:
	var frame: Array[SimEvent] = []
	var want: Array[SimEvent] = []
	for kind: SimEvent.Kind in [SimEvent.Kind.SHIP_DESTROYED, SimEvent.Kind.POD_EJECTED,
			SimEvent.Kind.POD_TOWED, SimEvent.Kind.SHIP_RESTORED]:
		for ship: int in 2:
			frame.append(SimEvent.new(kind, ship))
	want.assign(frame.filter(func(event: SimEvent) -> bool:
		return event.kind != SimEvent.Kind.SHIP_DESTROYED or event.ship == 0))
	var others: NetOthers = NetOthers.new()
	others.hear(frame, 1)
	if others.take_heard() != want:
		return "the agreed game does not give the teammate's loss and every pod's events"
	var none: Array[SimEvent] = []
	var kept: Array[SimEvent] = ShipSoundFeed.events_of(frame, 1, none, true)
	if kept != [frame[1]]:
		return "of a guess %d events are heard, expected the own ship's loss alone" % kept.size()
	if ShipSoundFeed.events_of(frame, 1, none, false) != frame:
		return "a solo or replay flight's events were changed"
	return ""
