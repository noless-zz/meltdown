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
## the voice back. Then the host is out of the mine while the scene still flies, and he is
## heard on the radio (#3240). Only scratch profiles are written. The screenshot is skipped on a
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


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## In steps with drawn frames between, so the picture has its words (#3232).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var seat: AcceptanceCoopSeat = AcceptanceCoopSeat.take(CHECK, runner, frames, STATION_CHECK.PROFILE_FILE,
		STATION_CHECK.FITTING_FILE)
	var steps: Array[Callable] = AcceptancePicture.show_and_take(seat.base, SHIP_CHECK.SHOT_FOLDER, "%s_coop_mute.png" % step.id,
		"screenshot_muted", seat.in_game(_mute.bind(seat, step.run_seed)))
	steps.append(seat.in_game(_mute_and_back.bind(seat)))
	steps.append(seat.in_game(_on_the_radio.bind(seat)))
	seat.base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The host is heard, and the first press mutes him.
static func _mute(seat: AcceptanceCoopSeat, run_seed: int) -> String:
	var problem: String = seat.sit(run_seed)
	if problem != "":
		return problem
	var main: Node = seat.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var before: int = _talk(main, seat.pair)
	seat.base.measured["heard"] = {"before": before}
	if before <= 0:
		return "the scene does not hear the host before the mute"
	MENU_CHECK.tap(main)
	if not menu.is_open():
		return "the menu did not open in the co-op level"
	var model: DevMenuModel = menu.menu.model
	var rows: Array = MENU_CHECK.shown_kinds(model).filter(func(kind: String) -> bool:
		return DevMenuSpecTeam.ship_of(kind) >= 0)
	seat.base.measured["mute_rows"] = rows
	if rows != [ROW] or not _to_row(main, model):
		return "the menu's Mute rows are %s" % [rows]
	return _press_row(main, "Unmute Pilot 1")


## He is not heard until the second press.
static func _mute_and_back(seat: AcceptanceCoopSeat) -> String:
	var heard: Dictionary = seat.base.measured["heard"]
	var got: int = _talk(seat.main, seat.pair)
	heard["muted"] = got
	if got != 0:
		return "with the row reading \"Unmute Pilot 1\" the scene heard %d frames" % got
	var problem: String = _press_row(seat.main, "Mute Pilot 1")
	if problem != "":
		return problem
	got = _talk(seat.main, seat.pair)
	heard["after"] = got
	if got <= 0:
		return "with the row reading \"Mute Pilot 1\" the scene heard %d frames" % got
	(seat.main.get("dev_menu") as DevMenuWiring).menu.close()
	return ""


## The host is out, and heard at the pilot's own ship from then on.
static func _on_the_radio(seat: AcceptanceCoopSeat) -> String:
	var voice: VoiceWiring = seat.main.get("voice") as VoiceWiring
	if not voice.on_radio.is_empty():
		return "the host is on the radio while he flies"
	var problem: String = seat.pair.put_out(0)
	if problem != "":
		return problem
	var heard: Dictionary = seat.base.measured["heard"]
	heard["on_radio"] = _talk(seat.main, seat.pair)
	var own: Vector3 = (seat.main.get("session") as LocalSession).current_ship().position
	if heard["on_radio"] <= 0 or voice.on_radio != [0] or not voice.places[0].is_equal_approx(own):
		return "out of the mine, the host is heard for %d frames, on the radio: %s, %.1f m from the pilot" % [
			heard["on_radio"], voice.on_radio, voice.places[0].distance_to(own)]
	seat.base.summary = "the host was muted from the menu, is heard again, and on the radio once out: %s" % heard
	return ""


## Presses A on the row chosen, which must then read `wanted`.
static func _press_row(main: Node, wanted: String) -> String:
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	LEAVE_CHECK._press(main, {"buttons": {MENU_CHECK.A: true}})
	var reads: String = DevMenu.row_text(menu.menu.model, menu.menu.model.selected, false)
	return "" if menu.is_open() and reads == wanted else "the press left the row reading \"%s\"" % reads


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
