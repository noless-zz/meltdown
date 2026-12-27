extends RefCounted

## The `coop_mute` check (#3111, MP-9, MP-1, decision record 0005): the menu mutes a
## teammate during a co-op level. In `suites/m5.json`:
##
##     {"id": "coop_mute", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_mute"]}
##
## After the replay a host and a joiner (`AcceptanceCoopRunPair`) fly the team's run
## in-process, the scene takes the joiner's seat and the host talks a tone
## (`VoiceTone`). The menu button, the stick and A choose "Mute Pilot 1", the only
## such row: from then on the scene hears nothing of the host, whose frames still
## arrive, and the row reads "Unmute Pilot 1" (one screenshot). A second press brings
## the voice back. Only scratch profiles are written. The screenshot is skipped on a
## headless display.

const CHECK: String = "coop_mute"
const MENU_CHECK: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const STATION_CHECK: GDScript = preload("res://acceptance/checks/coop_station_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const LEAVE_CHECK: GDScript = preload("res://acceptance/checks/coop_leave_check.gd")
## The host's row: the first ship's.
const ROW: String = "mute_1"
## Frames of the host's voice that must reach the scene before it is judged.
const SPOKEN: int = 25
## Real time for those: half a second of talk, on a slow device too.
const TALK_MSEC: int = 10000


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if level_start == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(step.run_seed)
	if problem == "":
		STATION_CHECK._remove_scratch()
		level_start.run.store = ProfileStore.new(STATION_CHECK.PROFILE_FILE)
		level_start.run.ship.fittings = FittingStore.new(STATION_CHECK.FITTING_FILE)
		(main.get("destroyed") as DestroyedWiring).reset()
		level_start.coop_flown = pair.bot
		level_start.source = pair.bot.level_path()
		main.set("session", pair.bot_session)
		problem = _mute(runner, step.id, pair, measurements)
		(main.get("dev_menu") as DevMenuWiring).menu.close()
		STATION_CHECK._remove_scratch()
	level_start.coop_flown = null
	pair.stop()
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "the host was muted from the menu and is heard again: %s" % measurements["heard"]]


static func _mute(runner: AcceptanceRunner, step_id: String, pair: AcceptanceCoopRunPair,
		measurements: Dictionary) -> String:
	var main: Node = runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var heard: Dictionary = {}
	measurements["heard"] = heard
	heard["before"] = _talk(main, pair)
	if heard["before"] <= 0:
		return "the scene does not hear the host before the mute"
	MENU_CHECK.tap(main)
	if not menu.is_open():
		return "the menu did not open in the co-op level"
	var model: DevMenuModel = menu.menu.model
	var rows: Array = MENU_CHECK.shown_kinds(model).filter(func(kind: String) -> bool:
		return DevMenuSpecTeam.ship_of(kind) >= 0)
	measurements["mute_rows"] = rows
	if rows != [ROW] or not _to_row(main, model):
		return "the menu's Mute rows are %s" % [rows]
	for muted: bool in [true, false]:
		LEAVE_CHECK._press(main, {"buttons": {MENU_CHECK.A: true}})
		var reads: String = DevMenu.row_text(model, model.selected, false)
		if not menu.is_open() or reads != ("Unmute Pilot 1" if muted else "Mute Pilot 1"):
			return "the press left the row reading \"%s\"" % reads
		if muted:
			measurements["screenshot_muted"] = SHIP_CHECK._screenshot(runner, step_id, "coop_mute")
		var got: int = _talk(main, pair)
		heard["muted" if muted else "after"] = got
		if got < 0 or (got > 0) == muted:
			return "with the row reading \"%s\" the scene heard %d frames" % [reads, got]
	return ""


## The host talks until `SPOKEN` of its frames reached the scene's client; how many of
## them the scene's voice took to play, or -1 when they never arrived.
static func _talk(main: Node, pair: AcceptanceCoopRunPair) -> int:
	var voice: VoiceWiring = main.get("voice") as VoiceWiring
	var inbox: VoiceInbox = pair.bot.coop.client.voice.inbox
	MENU_CHECK.frame(main, {})
	var heard: int = voice.heard.get(0, 0)
	var arrived: int = inbox.taken + inbox.dropped
	var tone: Array[PackedByteArray] = VoiceTone.frames(SPOKEN)
	var said: int = 0
	var from: int = Time.get_ticks_msec()
	while inbox.taken + inbox.dropped < arrived + SPOKEN:
		var gone: int = Time.get_ticks_msec() - from
		if gone > TALK_MSEC:
			return -1
		if said * 1000 <= gone * VoiceMessages.FRAMES_PER_SECOND:  # A real talker's rate.
			pair.host.coop.client.speak(tone[said % tone.size()])
			said += 1
		pair.tick()
		MENU_CHECK.frame(main, {})
		OS.delay_msec(1)
	MENU_CHECK.frame(main, {})
	return voice.heard.get(0, 0) - heard


## Steps the open menu to the host's row, through its section.
static func _to_row(main: Node, model: DevMenuModel) -> bool:
	for press: int in LEAVE_CHECK.MOST_PRESSES:
		if model.kind() == ROW:
			return true
		var section: int = DevMenuRows.section_of(model.selected)
		if section != -1 and (model.spec.sections[section]["kinds"] as Array).has(ROW):
			LEAVE_CHECK._press(main, {"buttons": {MENU_CHECK.A: true}})
		else:
			LEAVE_CHECK._press(main, {"right_stick": LEAVE_CHECK.DOWN})
	return false
