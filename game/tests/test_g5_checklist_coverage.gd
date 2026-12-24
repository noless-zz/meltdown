extends RefCounted

## The G5 checklist holds the owner's co-op headset session (#2389, gate #2312;
## DEV-6, ARC-4). `M5_CHECKS` is every headset check the M5 issues and their
## merged pull requests asked for, by source, mapped to the step that covers it
## or to "dropped: <reason>". The M5 issues whose pull requests said no check
## was needed are listed too, so `M5_ISSUES` is covered in full. The same table
## is on gate #2312.

const NameCheck := preload("res://tests/name_check.gd")
const PATH: String = "res://data/checklists/g5.json"
const G6_PATH: String = "res://data/checklists/g6.json"
const DROPPED: String = "dropped: "

## Every issue of milestone M5 but the gate and this checklist.
const M5_ISSUES: Array[int] = [2286, 2287, 2288, 2289, 2290, 2291, 2292, 2293, 2294, 2295, 2296, 2297,
	2298, 2299, 2300, 2301, 2302, 2303, 2304, 2305, 2306, 2307, 2308, 2309, 2310, 2311, 2350]

const M5_CHECKS: Dictionary[String, String] = {
	"#2297 / #2381: the station reads at a glance": "station_reads",
	"#2297 / #2381: the letter pad is easy to hit, its rows easy to reach": "letter_pad",
	"#2702: the room code is colours with symbols on the pad and in the lobby, with a tile for each slot (guns, ready, link)": "code_join",
	"#2296 / #2327: lobby with players, ready marks and one launch": "lobby_ready",
	"#2382: two headsets on one Wi-Fi: one hosts, the other lists it, joins, marks ready": "local_join",
	"#2293 / #2322: the Quest hears hosts on the local network (multicast lock open question)":
		"local_join",
	"#2388: a player on another network types the code, gets in, both fly and hear each other": "code_join",
	"#2294 / #2319: the server hands out a code and finds the room by it": "code_join",
	"#2295 / #2342: the relay carries the game when headsets cannot reach each other": "code_join",
	"#2292 / #2317: the dedicated server (the room server on the VM) hosts the room": "code_join",
	"#2385: the G5 two-headset session is the real check of flying from the base": "launch_together",
	"#2306 / #2343: other ships move smoothly at 150 ms, heads turn the right way": "other_ships",
	"#2305 / #2341: head directions reach the others (seen once #2306 draws them)": "other_ships",
	"#2742 / #2922: other ships' engines and wall hits sound from their ships, fading with distance": "other_ships",
	"#2291 / #2337: the feel of prediction in the headset": "own_ship_feel",
	"#2307 / #2335: each player keeps their own preset, judged in the G5 session": "own_comfort",
	"#2361: both grips talk, the microphone is asked for once, the ship does not roll or lift": "voice_mic",
	"#2309 / #2338 / #2340: the Opus voice codec runs on the Quest": "voice_mic",
	"#2310 / #2346 / #2353 / #2361: voices clear and from the right ship": "voice_heard",
	"#2310: a per-player mute": "voice_mute",
	"#2289 / #2320: a run is won when one ship escapes": "level_end",
	"#2302 / #2331: crew and unlocks saved to every player's profile": "level_end",
	"#2299 / #2332: salvage comes from one pool, banked by every pilot": "level_end",
	"#2387: the level end banks each pilot's share and opens the base": "level_end",
	"#2304 / #2347 / #2387: host lost: pilots home with the reason, nothing banked": "host_lost",
	"#2287 / #2350 / #2352: the hosting run shows the host under 370 kbps": "device_run_m5",
	"#2311 / #2348: m5 suite, a hosting headset meets PRF-9": "device_run_m5",
	"#2306 / #2356: the m5 screenshots show three other ships with crew marks": "device_run_m5",
	"#2392: the m5 coop_pods screenshots show the pod and the repair ring": "device_run_m5",
	"#2286 / #2323 / #2348: the 30-minute soak at 150 ms and 2% loss": "coop_soak",
	"#2312: two headsets at home plus one remote finish a run with voice": "gate_run",
	"#2288 / #2318: robots scale with players": DROPPED + "the pull request found nothing to check",
	"#2290 / #2326: rollback": DROPPED + "nothing in the game uses it yet (the pull request)",
	"#2298 / #2329 / #2391 / #2413: the shaft is picked, the run goes on deeper": "level_end",
	"#2700 / #2887: any player may pick the shaft, the first pick counts on every headset": "level_end",
	"#2300 / #2333 / #2392: a destroyed ship leaves a pod to tow, easy to find": "escape_pod",
	"#2301 / #2334 / #2392: a towed pod is restored at the repair point, towing feels clear": "escape_pod",
	"#2303 / #2339 / #2393: rejoin within five minutes, easy to find": "rejoin",
	"#2308 / #2336 / #2394: the headset-off overlay is calm, the others see who is away": "headset_off",
}


static func _g5() -> Checklist:
	return Checklist.load_file(PATH)


func test_the_g5_checklist_loads_and_every_step_says_what_to_do_and_see() -> String:
	var g5: Checklist = _g5()
	if not g5.is_valid():
		return g5.error
	if g5.id != "g5" or g5.issue != 2312:
		return "id %s, issue %d; want g5 on gate #2312" % [g5.id, g5.issue]
	for step: ChecklistStep in g5.steps:
		if step.id == "" or step.do_text.strip_edges() == "" or step.look_for.strip_edges() == "":
			return "step \"%s\" lacks an id, a do or a look_for" % step.id
	return ""


func test_every_m5_check_maps_to_a_step_or_a_reason() -> String:
	var g5: Checklist = _g5()
	for source: String in M5_CHECKS:
		var target: String = M5_CHECKS[source]
		if target.begins_with(DROPPED):
			if target.length() <= DROPPED.length() + 3:
				return "%s is dropped with no reason" % source
		elif g5.step(target) == null:
			return "%s maps to %s, which g5.json lacks" % [source, target]
	return ""


func test_every_m5_issue_is_a_source() -> String:
	var sources: String = " ".join(M5_CHECKS.keys())
	for issue: int in M5_ISSUES:
		if not sources.contains("#%d" % issue):
			return "M5 issue #%d has no line in the coverage table" % issue
	return ""


func test_every_step_answers_an_m5_check() -> String:
	var mapped: Array[String] = []
	mapped.assign(M5_CHECKS.values())
	for step: ChecklistStep in _g5().steps:
		if not mapped.has(step.id):
			return "step %s answers no M5 check" % step.id
	return ""


func test_the_owners_run_is_its_own_last_part() -> String:
	var g5: Checklist = _g5()
	var want: Array[String] = ["Base and lobby", "Joining", "Flying together", "Voice", "Ending a level", "Dropping out",
		"Device runs", "The gate run"]
	if g5.parts != want:
		return "parts %s" % [g5.parts]
	var last: ChecklistStep = g5.steps[-1]
	return "" if last.id == "gate_run" else "the last step is %s, want gate_run" % last.id


func test_g5_progress_is_kept_apart_from_g6() -> String:
	var store: ChecklistStore = ChecklistStore.new()
	store.prefix = "user://test_g5_checklist_"
	var g5_path: String = store.path_for("g5")
	var g6_path: String = store.path_for("g6")
	if g5_path == g6_path:
		return "both save to %s" % g5_path
	DirAccess.remove_absolute(g5_path)
	DirAccess.remove_absolute(g6_path)
	var g5: ChecklistSession = ChecklistSession.new(_g5())
	g5.mark(0, ChecklistSession.PASS, "", {"preset": 1, "source": "page"}, "2026-12-14T08:00:00Z")
	var problem: String = store.save(g5, "abc123")
	if problem != "":
		return problem
	var g6: ChecklistSession = ChecklistSession.new(Checklist.load_file(G6_PATH))
	var taken: int = store.load_into(g6)
	var again: ChecklistSession = ChecklistSession.new(_g5())
	var back: int = store.load_into(again)
	DirAccess.remove_absolute(g5_path)
	if taken != 0 or not g6.marks.is_empty():
		return "G6 took %d marks from the G5 save" % taken
	return "" if back == 1 and again.marks.has("station_reads") else "G5 took back %s" % again.marks


func test_the_build_still_opens_on_g6() -> String:
	var shown: String = ChecklistWiring.default_path()
	return "" if shown == G6_PATH else "the board would open %s" % shown


func test_no_step_names_the_original_games() -> String:
	for step: ChecklistStep in _g5().steps:
		for text: String in [step.id, step.do_text, step.look_for]:
			var banned: String = NameCheck.banned_word(text)
			if banned != "":
				return "step %s uses \"%s\" (NAM-3)" % [step.id, banned]
	return ""
