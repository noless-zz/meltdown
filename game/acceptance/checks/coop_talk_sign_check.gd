extends RefCounted

## The `coop_talk_sign` check (#3271, MP-9, CMF-8, decision record 0005): the sign a
## co-op pilot sees while they talk. In `suites/m5.json`:
##
##     {"id": "coop_talk_sign", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_talk_sign"]}
##
## After the replay a host and a joiner (`AcceptanceCoopRunPair`) fly the team's run
## in-process and the scene takes the joiner's seat. Both grips are held and the sign
## must say, one after the other, that the voice goes out, that the microphone hears
## nothing, that no frame leaves, and that the microphone is not allowed; one
## screenshot of each. Then the grips are let go and the sign must be gone.
##
## No step may ask for the microphone, so the voice's frames, its clock and the
## permission are stand-ins here (`Spoken`); the frames still leave for the host.
## The screenshots are skipped on a headless display.

const CHECK: String = "coop_talk_sign"
const MENU_CHECK: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const STATION_CHECK: GDScript = preload("res://acceptance/checks/coop_station_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const HELD: Dictionary = {"left_grip": 1.0, "right_grip": 1.0}
const FRAME_SECONDS: float = 0.02
## Longer than any of the sign's own times.
const SAID_SECONDS: float = 1.5
const LOUD: float = 0.3


## A microphone that hears what it is told: a frame a call, `loudest_said` loud.
class Spoken extends VoiceCapture:
	var says: bool = true
	var loudest_said: float = LOUD

	func _init() -> void:
		available = true
		input_switch = func(_on: bool) -> void: pass

	func start(_microphone: AudioStreamPlayer) -> void:
		pass

	func stop() -> void:
		pass

	func take_frames() -> Array[Array]:
		var frames: Array[Array] = []
		loudest = 0.0
		if talking and says:
			loudest = loudest_said
			encoded += 1
			frames.append([encoded, VoiceTone.frames(1)[0]])
		return frames


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var seat: AcceptanceCoopSeat = AcceptanceCoopSeat.take(CHECK, runner, frames, STATION_CHECK.PROFILE_FILE,
		STATION_CHECK.FITTING_FILE)
	var voice: VoiceWiring = runner.main.get("voice") as VoiceWiring
	var permission: VoiceMicPermission = voice.permission
	var clock: Callable = voice.clock
	frames.on_end(func() -> void:
		voice.permission = permission
		voice.clock = clock)
	var steps: Array[Callable] = []
	for shown: Array in [["sending", _sending.bind(seat, step.run_seed)], ["no_sound", _no_sound.bind(seat)],
			["not_sending", _not_sending.bind(seat)], ["not_allowed", _not_allowed.bind(seat)]]:
		steps.append_array(AcceptancePicture.show_and_take(seat.base, SHIP_CHECK.SHOT_FOLDER,
			"%s_%s.png" % [step.id, shown[0]], "screenshot_%s" % shown[0], seat.in_game(shown[1])))
	steps.append(seat.in_game(_let_go.bind(seat)))
	seat.base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _sending(seat: AcceptanceCoopSeat, run_seed: int) -> String:
	var problem: String = seat.sit(run_seed)
	if problem != "":
		return problem
	var voice: VoiceWiring = _voice(seat)
	_allow(voice, true)
	MENU_CHECK.frame(seat.main, {})  # The voice takes the game over on its first frame.
	voice.capture.stop()
	voice.capture = Spoken.new()
	if voice.sign == null or voice.sign.visible:
		return "the sign is missing, or shows before the pilot talks"
	var before: int = seat.pair.bot.coop.client.voice.sent
	problem = _hold(seat, VoiceSignState.SENDING, "")
	var left: int = seat.pair.bot.coop.client.voice.sent - before
	seat.base.measured["frames_sent"] = left
	return problem if problem != "" or left > 0 else "the sign says sending and no frame left for the host"


static func _no_sound(seat: AcceptanceCoopSeat) -> String:
	(_voice(seat).capture as Spoken).loudest_said = 0.0
	return _hold(seat, VoiceSignState.NO_SOUND, VoiceSignState.NO_SOUND)


static func _not_sending(seat: AcceptanceCoopSeat) -> String:
	(_voice(seat).capture as Spoken).says = false
	return _hold(seat, VoiceSignState.NOT_SENDING, VoiceSignState.NO_FRAMES)


## As if the microphone never started, because the system refused it.
static func _not_allowed(seat: AcceptanceCoopSeat) -> String:
	var voice: VoiceWiring = _voice(seat)
	_allow(voice, false)
	var player: AudioStreamPlayer = seat.main.get_node(VoiceWiring.MICROPHONE_NAME) as AudioStreamPlayer
	player.stream = null
	return _hold(seat, VoiceSignState.NOT_SENDING, VoiceSignState.REFUSED)


static func _let_go(seat: AcceptanceCoopSeat) -> String:
	MENU_CHECK.frame(seat.main, {})
	if _voice(seat).sign.visible:
		return "the sign stays after the grips are let go"
	seat.base.summary = "the talk sign showed each state and went with the grips"
	return ""


## Holds both grips for `SAID_SECONDS` of the voice's clock; the sign must then show
## `state` with the words of `words`.
static func _hold(seat: AcceptanceCoopSeat, state: String, words: String) -> String:
	var voice: VoiceWiring = _voice(seat)
	var from: float = float(voice.clock.call())
	for index: int in ceili(SAID_SECONDS / FRAME_SECONDS):
		var now: float = from + (index + 1) * FRAME_SECONDS
		voice.clock = func() -> float: return now
		seat.pair.tick()  # Drawing the last picture may have taken long enough for the host to count as silent.
		MENU_CHECK.frame(seat.main, HELD)
	var wanted: String = str(voice.sign.look.words.get(words, ""))
	var shown: String = voice.sign.label.text
	(seat.base.measured.get_or_add("signs", {}) as Dictionary)[state + (": " + shown.replace("\n", " ") if shown != "" else "")] = \
		snappedf(voice.sign_state.level, 0.01)
	if not voice.sign.visible or voice.sign_state.state != state or shown != wanted:
		return "the sign says \"%s\" (%s, visible: %s), not \"%s\" (%s)" % [shown, voice.sign_state.state,
			voice.sign.visible, wanted, state]
	return ""


static func _allow(voice: VoiceWiring, allowed: bool) -> void:
	voice.permission = VoiceMicPermission.new(func() -> bool: return allowed, func() -> bool: return allowed)
	if not allowed:
		voice.permission.answered(VoiceMicPermission.ANDROID_PERMISSION, false)


static func _voice(seat: AcceptanceCoopSeat) -> VoiceWiring:
	return seat.main.get("voice") as VoiceWiring
