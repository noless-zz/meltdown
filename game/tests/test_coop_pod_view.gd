extends RefCounted

## The co-op escape pods, tows and repair point are drawn and heard (#2392,
## COOP-3, MP-2): a pod shows where a ship was lost, a line joins it to the
## ship towing it, the repair point is a ring the size of the pods'
## `repair_reach`, and a one-ship run shows none of it. Co-op prediction hands
## the view a new copy of the sim every tick, and the pod keeps its one node.
## In co-op which pods there are is the agreed game's (#3023); what two headsets
## are shown over a slow link is `test_net_drawn_pods.gd`'s.
## Drawing and hearing them leave the sim's hash as it was (ARC-1). The flight
## is `test_coop_pods_tow.gd`'s.

const Tow := preload("res://tests/test_coop_pods_tow.gd")
const TICKS: int = 600
const DT: float = 1.0 / 60.0


func test_the_shipped_look_is_the_fallback() -> String:
	var look: Dictionary = CoopPodLook.parse(FileAccess.get_file_as_string(CoopPodLook.DEFAULT_FILE))
	if look.has("error"):
		return "the shipped look was rejected: %s" % look["error"]
	return "" if look == CoopPodLook.FALLBACK else "the shipped look %s is not the fallback" % [look]


func test_a_bad_look_names_the_key() -> String:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CoopPodLook.DEFAULT_FILE))
	var cases: Dictionary[String, Variant] = {"pod_color": [1, 2, 0], "pod_radius_m": 9, "repair_text": " ",
		"blink_hz": "fast"}
	for key: String in cases:
		var broken: Dictionary = shipped.duplicate()
		broken[key] = cases[key]
		var error: String = CoopPodLook.parse(JSON.stringify(broken)).get("error", "")
		if not error.contains(key):
			return "%s = %s gave \"%s\"" % [key, cases[key], error]
	var extra: Dictionary = shipped.duplicate()
	extra["pod_colour"] = [0, 0, 1]
	return "" if CoopPodLook.parse(JSON.stringify(extra)).get("error", "").contains("pod_colour") \
		else "an unknown key was let through"


func test_a_solo_run_shows_no_pod_or_repair_point() -> String:
	var problem: Array[String] = []
	var sim: Sim = ServerMain.header_for(Tow.LEVEL_SEED, 1, problem).run()
	var view: CoopPodView = CoopPodView.new(CoopPodLook.FALLBACK)
	view.show_pods(sim, 0, DT)
	var shown: bool = view.repair_shown() or view.shown_pods() > 0
	view.free()
	return "a solo run drew pods or the repair point" if shown else ""


func test_the_pod_its_tow_and_the_repair_point_follow_the_flight() -> String:
	var host: Sim = Tow._header().run()
	var wall: Tow.WallPilot = Tow.WallPilot.new()
	wall.sim = host
	var view: CoopPodView = CoopPodView.new(CoopPodLook.FALLBACK)
	var seen: Array[String] = []
	var drawn: Sim = Sim.new()
	for tick: int in TICKS:
		host.step([Tow.TowPilot.steer(host), wall.next_input(tick)] as Array[ShipInput])
		# A fresh copy every tick, as co-op prediction hands the view.
		SimSnapshot.copy(host, drawn)
		var before: int = SimHash.of(drawn)
		view.show_pods(drawn, 0, DT)
		if SimHash.of(drawn) != before:
			view.free()
			return "drawing changed the sim at tick %d" % tick
		var state: String = "pods %d tows %d" % [view.shown_pods(), view.tows_shown()]
		if seen.is_empty() or seen[-1] != state:
			seen.append(state)
		if not view.repair_shown():
			view.free()
			return "no repair point at tick %d" % tick
		if host.pods.pods.size() == 1 and view.pod_position(1).distance_to(host.pods.pods[0].position) > 2.0:
			view.free()
			return "the pod is drawn %s from where it is" % view.pod_position(1).distance_to(host.pods.pods[0].position)
		if host.pods.ejected[1] and not host.ships[1].is_destroyed():
			break
	var children: int = view.get_child_count()
	view.free()
	if seen != ["pods 0 tows 0", "pods 1 tows 0", "pods 1 tows 1", "pods 0 tows 0"]:
		return "drawn %s, expected no pod, a floating pod, a towed pod, then none" % [seen]
	# The repair ring and its word stay; the pod and its tow are gone.
	return "" if children == 2 else "%d nodes left under the view" % children


## Two ships and ship 1's pod, towed by ship 0 at `at` and turned by `turn` about y;
## the pod rides 3 m behind it.
static func _towed(at: Vector3, turn: float) -> Sim:
	var sim: Sim = Sim.new(1, 2)
	EscapePods.install(sim, EscapePodRules.new(), Vector3(50.0, 0.0, 0.0))
	sim.ships[0].position = at
	sim.ships[0].orientation = Basis(Vector3.UP, turn)
	var pod: EscapePod = EscapePod.new(1, at + sim.ships[0].orientation.z * 3.0)
	pod.towed_by = 0
	sim.pods.pods.append(pod)
	return sim


func test_a_towed_pod_is_placed_from_the_ship_as_drawn() -> String:
	var agreed: Sim = _towed(Vector3(1.0, 0.0, 0.0), 0.0)
	# Flown on from (1, 0, 0) and turned a quarter to the left: behind it is now +x.
	var drawn: Array[Transform3D] = [Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5.0, 0.0, 0.0)), Transform3D()]
	var view: CoopPodView = CoopPodView.new(CoopPodLook.FALLBACK)
	view.show_pods(agreed, 0, DT, drawn)
	var place: Vector3 = view.pod_position(1)
	var tows: int = view.tows_shown()
	var line: Vector3 = (view.get_node("Tow1") as Node3D).position
	view.free()
	if tows != 1 or place.distance_to(Vector3(8.0, 0.0, 0.0)) > 0.001:
		return "%d tows and the pod at %s, expected one 3 m behind the drawn ship" % [tows, place]
	return "" if line.distance_to(Vector3(6.5, 0.0, 0.0)) < 0.001 else "the middle of the tow line is at %s" % line


func test_a_floating_pod_stays_where_it_was_left() -> String:
	var agreed: Sim = _towed(Vector3.ZERO, 0.0)
	var pod: EscapePod = agreed.pods.pods[0]
	pod.towed_by = -1
	var drawn: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(5.0, 0.0, 0.0)), Transform3D()]
	var view: CoopPodView = CoopPodView.new(CoopPodLook.FALLBACK)
	view.show_pods(agreed, 0, DT, drawn)
	var floats: bool = view.tows_shown() == 0 and view.pod_position(1) == pod.position
	view.free()
	return "" if floats else "a floating pod was drawn towed or moved with a ship"


func test_the_pod_events_sound_where_they_happen() -> String:
	var at: Vector3 = Vector3(3.0, -2.0, 7.0)
	var events: Array[SimEvent] = [SimEvent.new(SimEvent.Kind.POD_EJECTED, 1, 0.0, at),
		SimEvent.new(SimEvent.Kind.POD_TOWED, 0, 1.0, at), SimEvent.new(SimEvent.Kind.SHIP_RESTORED, 1, 0.0, at)]
	var hits: Array[SoundCueHit] = SoundCueEvents.new().feed(events, [] as Array[Projectile],
		[ShipState.new(), ShipState.new()] as Array[ShipState])
	var table: SoundCueTable = SoundCueTable.load_file()
	for hit: SoundCueHit in hits:
		if not hit.position.is_equal_approx(at):
			return "%s sounds at %s, not where it happened" % [hit.cue, hit.position]
		if table.silent.has(hit.cue) or not table.cues.has(hit.cue):
			return "%s has no sound" % hit.cue
	return "" if hits.size() == 3 else "%d cues for three pod events" % hits.size()
