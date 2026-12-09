extends RefCounted

## A shaft confirm builds the next level a frame later, behind a dark frame
## (#1980, RUN-1, RUN-3, CMF-8, PRF-7, MP-2). The headset keeps showing the
## last frame sent while a frame's `_process` runs, so the confirm frame only
## hides the panel and the dig and holds the fade fully dark; the next frame
## builds the level, and the fade into it starts on the frame after that.

const FRAME: float = 1.0 / 90.0
const RUN_SOURCE: String = "run:12345"
## The dig before the panel plays a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 2700
## How long the test hook stalls the build: far longer than a frame.
const SLOW_BUILD_MSEC: int = 60


## The main scene flying run 12345's first level, its escape screen pressed
## and the shaft panel open and taking presses after the dig, as after the
## escape screen's press (`EscapeEndWiring.update`). Null if the panel never shows.
func _main_at_the_panel() -> Node:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var level_start: LevelStart = main.get("level_start")
	var destroyed: DestroyedWiring = main.get("destroyed")
	var run: RunWiring = level_start.choose(RUN_SOURCE)
	destroyed.escape.run = run
	main.call("restart_level")
	# Where the escape screen's press leaves its sequence: restarted, still dark.
	destroyed.escape.sequence.state = DestroyedSequence.State.RESTARTED
	destroyed.escape.sequence.elapsed = 0.0
	var choice: ShaftChoiceWiring = destroyed.escape.choice
	if not choice.open(run, {}):
		main.free()
		return null
	var waited: int = 0
	while not choice.choosing() and waited < WAIT_FRAMES:
		_frame(main, false)
		waited += 1
	_frame(main, false)  # A frame with A up, so the press below is a fresh one.
	if not choice.choosing():
		main.free()
		return null
	return main


func _frame(main: Node, confirm: bool) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {DestroyedWiring.RESTART_BUTTON: true} if confirm else {}
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)


func test_the_confirm_frame_builds_nothing_and_holds_the_view_dark() -> String:
	var main: Node = _main_at_the_panel()
	if main == null:
		return "the shaft panel never showed"
	var choice: ShaftChoiceWiring = (main.get("destroyed") as DestroyedWiring).escape.choice
	var fade: FadeOverlay = main.get("fade_overlay")
	var before: LocalSession = main.get("session")
	var source: String = (main.get("level_start") as LevelStart).source
	_frame(main, true)
	var problem: String = ""
	if choice.is_open():
		problem = "A did not take the highlighted shaft"
	elif main.get("session") != before or (main.get("level_start") as LevelStart).source != source:
		problem = "the confirm frame built the next level"
	elif not bool(main.get("level_build_held")):
		problem = "the confirm frame did not hold the build for the next frame"
	elif fade.get_alpha() < 1.0:
		problem = "the confirm frame is not fully dark (alpha %.2f)" % fade.get_alpha()
	elif choice.panel.visible or choice.dig.visible:
		problem = "the confirm frame still shows the panel (%s) or the dig (%s)" % [choice.panel.visible,
			choice.dig.visible]
	main.free()
	return problem


func test_a_slow_build_stays_dark_until_it_is_done_then_fades_in() -> String:
	var main: Node = _main_at_the_panel()
	if main == null:
		return "the shaft panel never showed"
	var choice: ShaftChoiceWiring = (main.get("destroyed") as DestroyedWiring).escape.choice
	var fade: FadeOverlay = main.get("fade_overlay")
	var ended: LocalSession = main.get("session")
	var seen: Array[Dictionary] = []
	main.set("level_build_hook", func() -> void:
		OS.delay_msec(SLOW_BUILD_MSEC)  # The slowed build; shipped code never sets the hook.
		seen.append({"alpha": fade.get_alpha(), "panel": choice.panel.visible, "dig": choice.dig.visible,
			"built": main.get("session") != ended}))
	_frame(main, true)
	var problem: String = ""
	if not seen.is_empty():
		problem = "the confirm frame itself ran the build"
	if problem == "":
		_frame(main, false)
		problem = _judge_build(main, seen, ended, fade)
	if problem == "":
		_frame(main, false)
		if fade.get_alpha() >= 1.0:
			problem = "the frame after the build did not start the fade in"
	main.free()
	return problem


func _judge_build(main: Node, seen: Array[Dictionary], ended: LocalSession, fade: FadeOverlay) -> String:
	if seen.size() != 1:
		return "the frame after the confirm ran the build %d times" % seen.size()
	var during: Dictionary = seen[0]
	if bool(during["built"]):
		return "the level was in place before its build ran"
	if float(during["alpha"]) < 1.0 or bool(during["panel"]) or bool(during["dig"]):
		return "during the build the view was not fully dark with nothing shown: %s" % during
	if main.get("session") == ended or bool(main.get("level_build_held")):
		return "the frame after the confirm did not build the level"
	if fade.get_alpha() < 1.0:
		return "the fade went down on the build's own frame (alpha %.2f)" % fade.get_alpha()
	return ""


func test_a_restart_that_is_not_a_confirm_still_builds_on_its_frame() -> String:
	if LevelChange.to_build(false, LevelChange.RESTART) != LevelChange.RESTART \
			or LevelChange.to_build(false, LevelChange.LAUNCH) != LevelChange.LAUNCH:
		return "an end screen's press or the hub's launch no longer builds on its own frame"
	if LevelChange.to_build(false, LevelChange.CONFIRMED) != LevelChange.NONE:
		return "a confirm builds on its own frame"
	if LevelChange.to_build(true, LevelChange.NONE) != LevelChange.RESTART:
		return "a held confirm is not built on the next frame"
	if LevelChange.to_build(false, LevelChange.NONE) != LevelChange.NONE:
		return "a frame with no restart builds one"
	return ""


func test_the_fade_is_fully_dark_while_a_build_is_held() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	var alpha: float = LevelChange.fade_alpha(main.get("reset_hold"), main.get("destroyed"), main.get("dev_menu"),
		main.get("hub"), true)
	var open: float = LevelChange.fade_alpha(main.get("reset_hold"), main.get("destroyed"), main.get("dev_menu"),
		main.get("hub"))
	main.free()
	if alpha != 1.0:
		return "a held build shows the fade at %.2f" % alpha
	return "" if open == 0.0 else "with nothing up and no build held the fade is %.2f" % open
