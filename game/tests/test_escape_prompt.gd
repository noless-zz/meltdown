extends RefCounted

## The escape screen's prompt says where the press leads (#3114, RUN-1, RUN-3,
## CMF-8): the shaft choice after a level that is not the run's last, the base
## after the last one, and the same level again outside a run. Each case reads the
## prompt and then presses, so the words are held against what the press does,
## alone and in co-op, in the headset with either hand and in the flat build.

const DT: float = 1.0 / 60.0
const RUN_SEED: int = 3114
const TOOK: Dictionary = {"core_glass": 2}
## Longer than the end screen's fade and hold.
const HOLD_SECONDS: float = 6.0
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const SHAFTS: String = "{press}: choose the next shaft"
const BASE: String = "{press}: return to base"
const AGAIN: String = "{press} to fly again"
## A build: whether it is the headset, its hand, and how its press is named.
const BUILDS: Array[Array] = [
	[true, AimHand.RIGHT, "Press A"], [true, AimHand.LEFT, "Press X"], [false, AimHand.RIGHT, "Press Enter"],
]


func test_alone_a_middle_level_leads_to_the_shafts() -> String:
	return _in_each_build(false, 0, SHAFTS)


func test_alone_the_last_level_leads_to_the_base() -> String:
	return _in_each_build(false, 2, BASE)


func test_alone_a_level_outside_a_run_flies_again() -> String:
	return _in_each_build(false, -1, AGAIN)


func test_in_co_op_a_middle_level_leads_to_the_shafts() -> String:
	return _in_each_build(true, 1, SHAFTS)


func test_in_co_op_the_last_level_leads_to_the_base() -> String:
	return _in_each_build(true, 2, BASE)


func test_in_co_op_a_level_outside_a_run_leads_to_the_base() -> String:
	return _in_each_build(true, -1, BASE)


## A run whose shafts could not be read flies on without a choice, so the prompt names none.
func test_a_run_without_shafts_names_no_shaft() -> String:
	var wiring: DestroyedWiring = _wiring(false, 0)
	wiring.escape.run.shafts = null
	var problem: String = _judge(wiring, _escaped(1), [false, AimHand.RIGHT, "Press Enter"], AGAIN)
	_free(wiring)
	return problem


## Every prompt of the screen, on the board as seen from the eye.
func test_the_prompts_fit_the_board() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var look: Dictionary = EscapeScreenLook.load_file()
	var screen: EscapeScreen = EscapeScreen.new(look, lists)
	var prompt: Label3D = screen.get_node(EscapeScreen.PROMPT_NAME) as Label3D
	var board: Rect2 = screen.scene().board_at(prompt.position.z)
	var problem: String = ""
	for build: Array in BUILDS:
		for words: String in [lists.shaft_prompt(build[0], build[1]), lists.base_prompt(build[0], build[1]), ""] as Array[String]:
			screen.show_state(true, true, 30.0, build[0], false, "", words)
			var size: Vector2 = ThemeDB.fallback_font.get_string_size(prompt.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				prompt.font_size) * prompt.pixel_size
			var at: Vector2 = Vector2(prompt.position.x, prompt.position.y)
			if not board.encloses(Rect2(at - size * 0.5, size)):
				problem = "\"%s\" is %.2f m wide on a board of %.2f m" % [prompt.text, size.x, board.size.x]
	screen.free()
	return problem


func test_a_headset_shaft_prompt_with_a_fixed_button_is_rejected() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EndScreenListsLook.DEFAULT_FILE))
	data["shaft_prompt_xr"] = "Press A: choose the next shaft"
	var error: String = str(EndScreenListsLook.parse(JSON.stringify(data)).get("error", ""))
	return "" if error.contains("shaft_prompt_xr") else "a fixed button gives \"%s\"" % error


static func _in_each_build(in_coop: bool, escapes: int, wanted: String) -> String:
	for build: Array in BUILDS:
		var wiring: DestroyedWiring = _wiring(in_coop, escapes)
		var rig: Node3D = _rig(build[1])
		rig.add_child(wiring.escape.screen)
		wiring.aiming.rig = rig
		wiring.escape.choice.aiming.rig = rig
		var problem: String = _judge(wiring, _escaped(2 if in_coop else 1), build, wanted)
		_free(wiring)
		rig.free()
		if problem != "":
			return "%s, %s: %s" % ["headset" if build[0] else "flat", build[1], problem]
	return ""


## Why the prompt is not `wanted` in `build`, or the press does something else, or "".
static func _judge(wiring: DestroyedWiring, session: LocalSession, build: Array, wanted: String) -> String:
	for frame: int in roundi(HOLD_SECONDS / DT):
		_frame(wiring, session, build, false)
	var words: String = wanted.replace("{press}", build[2])
	var screen: EscapeScreen = wiring.escape.screen
	if not screen.prompt_visible() or screen.prompt_text() != words:
		return "the prompt reads \"%s\", not \"%s\"" % [screen.prompt_text(), words]
	var restarts: bool = _frame(wiring, session, build, true)
	if wiring.escape.choice.is_open() != (wanted == SHAFTS) or restarts == (wanted == SHAFTS):
		return "under \"%s\" the press %s" % [words, "opened the shafts" if wiring.escape.choice.is_open() else "did not"]
	return ""


static func _frame(wiring: DestroyedWiring, session: LocalSession, build: Array, pressed: bool) -> bool:
	session.advance(DT)
	wiring.read_buttons({wiring.restart_button() if build[0] else DestroyedWiring.KEYBOARD_BUTTON: pressed})
	return wiring.update(session, DT, HeadRecentre.new(), build[0])


## The scene's end screens after `escapes` escaped levels of a three-level run; -1 for no run.
static func _wiring(in_coop: bool, escapes: int) -> DestroyedWiring:
	var wiring: DestroyedWiring = DestroyedWiring.new()
	var end: EscapeEndWiring = wiring.escape
	end.screen = EscapeScreen.new(end.look, end.lists)
	wiring.level_start = LevelStart.new()
	end.in_coop = in_coop
	if in_coop:
		end.coop_run = _team_run(escapes) if escapes >= 0 else null
		return wiring
	if escapes < 0:
		return wiring
	var run: RunWiring = RunWiring.new(RUN_SEED)
	for level: int in escapes:
		run.after_level(ExitRule.Outcome.ESCAPED, 1.0, TOOK.duplicate())
	end.run = run
	wiring.level_start.run = run
	wiring.level_start.source = run.level_source()
	return wiring


static func _team_run(escapes: int) -> CoopRun:
	var team: CoopRun = CoopRun.new(RUN_SEED, true)
	for level: int in escapes:
		team.choose(team.escape_for_choice(TOOK.duplicate())[0])
		team.begin_level()
	return team


static func _escaped(ships: int) -> LocalSession:
	var session: LocalSession = LocalSession.new(RUN_SEED)
	session.fly_ships(Replay.new(RUN_SEED, ships), [ShipInputSource.new()] as Array[ShipInputSource])
	for ship: ShipState in session.sim.ships:
		ship.escaped = true
	return session


static func _rig(hand: String) -> Node3D:
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = hand == AimHand.LEFT
	rig.set("mapping", mapping)
	return rig


static func _free(wiring: DestroyedWiring) -> void:
	wiring.escape.choice.close()
	wiring.escape.screen.free()
