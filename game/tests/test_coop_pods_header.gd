extends RefCounted

## Every co-op header carries the escape pods and the level's repair point
## (#2392, COOP-3, GEN-1), so each peer's `header.run()` installs them; a level
## flown alone has none, and the pods line round-trips (`ReplayPodsLine`).

const LEVEL_SEED: int = 2392
const POD_FILE: String = "res://data/coop/pod.json"


static func _coop_header(players: int = 2) -> Replay:
	var problem: Array[String] = []
	var source: Replay = ServerMain.header_for(LEVEL_SEED, 1, problem)
	return null if source == null else CoopStart.header(source, players)


func test_a_coop_sim_built_as_the_game_builds_it_has_pods_and_a_repair_point() -> String:
	var header: Replay = _coop_header()
	if header == null:
		return "seed %d built no co-op header" % LEVEL_SEED
	var level: LevelDef = SeedLevel.load_level(LEVEL_SEED)
	var sim: Sim = header.run()
	if sim.pods == null:
		return "the co-op sim has no pod rules installed"
	if sim.pods.repair_point.distance_to(level.start_position()) > 0.001:
		return "repair point %s, expected the level start %s" % [sim.pods.repair_point, level.start_position()]
	var shipped: EscapePodRules = EscapePodRules.parse_json(FileAccess.get_file_as_string(POD_FILE))
	if sim.pods.rules.values_hash() != shipped.values_hash():
		return "the installed pod rules are not the shipped pod.json"
	if RepairPoint.check(level, sim.pods.repair_point, sim.ships[0].radius) != "":
		return RepairPoint.check(level, sim.pods.repair_point, sim.ships[0].radius)
	return ""


func test_a_level_flown_alone_has_no_pods() -> String:
	var level: LevelDef = SeedLevel.load_level(LEVEL_SEED)
	var session: LocalSession = LocalSession.for_level(level, LEVEL_SEED)
	if session.sim.pods != null or session.replay.pod_rules != null:
		return "a solo level installed pod rules"
	if session.replay.to_text().contains("\npods "):
		return "a solo level's replay wrote a pods line"
	return ""


func test_every_peer_builds_the_same_header_text() -> String:
	var host: Replay = _coop_header(3)
	var client: Replay = _coop_header(3)
	if host == null or client == null:
		return "no co-op header"
	if host.to_text() != client.to_text():
		return "two peers built different co-op headers from the same seed"
	if not host.to_text().begins_with("%s %d\n" % [Replay.FORMAT_NAME, ReplayPodsLine.VERSION]):
		return "the co-op header is not written as version %d" % ReplayPodsLine.VERSION
	return ""


func test_the_pods_line_round_trips() -> String:
	var replay: Replay = Replay.new(7, 2)
	replay.pod_rules = EscapePodRules.parse_json(FileAccess.get_file_as_string(POD_FILE))
	replay.repair_point_mm = Vector3i(1500, -2000, -60250)
	var again: Replay = Replay.from_text(replay.to_text())
	if again.error != "":
		return again.error
	if again.pod_rules == null or again.pod_rules.values_hash() != replay.pod_rules.values_hash():
		return "the pod rules changed on the way through the text"
	if again.repair_point_mm != replay.repair_point_mm:
		return "repair point %s, expected %s" % [again.repair_point_mm, replay.repair_point_mm]
	if again.to_text() != replay.to_text():
		return "the text changed on a second write"
	var sim: Sim = again.run()
	if sim.pods == null or sim.pods.repair_point != Vector3(1.5, -2.0, -60.25):
		return "running the replay did not install its pods at the repair point"
	var plain: Replay = Replay.new(7, 2)
	if plain.to_text().contains("pods ") or plain.run().pods != null:
		return "a replay without pod rules wrote or installed pods"
	return ""


func test_a_bad_pods_line_is_refused_with_its_reason() -> String:
	var point: String = ',"repair_point":[0,0,-1000]}'
	var good: String = '{"radius":0.6,"tow_reach":6,"tow_speed":18,"trail":3,"repair_reach":4,"restore_hull":0.5'
	var cases: Dictionary = {
		"%s 30\nseed 1\nships 2\npods %s}\ninputs\n" % [Replay.FORMAT_NAME, good]: "repair_point",
		"%s 30\nseed 1\nships 2\npods %s,\"repair_point\":[0,0.5,0]}\ninputs\n" % [Replay.FORMAT_NAME, good]:
				"whole millimetres",
		"%s 30\nseed 1\nships 2\npods %s%s\npods %s%s\ninputs\n" % [Replay.FORMAT_NAME, good, point, good, point]:
				"'pods' appears twice",
		"%s 29\nseed 1\nships 2\npods %s%s\ninputs\n" % [Replay.FORMAT_NAME, good, point]: "version 30",
		"%s 30\nseed 1\nships 2\npods {\"radius\":0.6%s\ninputs\n" % [Replay.FORMAT_NAME, point]: "missing key",
		"%s 30\nseed 1\nships 2\npods [1]\ninputs\n" % Replay.FORMAT_NAME: "one JSON object",
	}
	for text: String in cases:
		var replay: Replay = Replay.from_text(text)
		if not replay.error.contains(cases[text]):
			return "%s gave \"%s\", expected it to name %s" % [text.c_escape(), replay.error, cases[text]]
	return ""


func test_a_broken_pod_file_leaves_pods_off() -> String:
	var replay: Replay = Replay.new(1, 1)
	var level: LevelDef = SeedLevel.load_level(LEVEL_SEED)
	var problem: String = CoopPodFile.add_to(replay, level, "res://data/coop/no_such_pod.json")
	if problem == "" or replay.pod_rules != null:
		return "a missing pod file still turned pods on"
	if CoopPodFile.add_to(replay, null) == "" or replay.pod_rules != null:
		return "a missing level still turned pods on"
	return ""
