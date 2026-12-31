extends "res://tests/hub_dock_checks.gd"

## The main scene's base with teammates who talk and listen (#3299), for the tests of
## `VoiceAtBase`. A base script, so each of them keeps under the 300-line limit.

const Talk: GDScript = preload("res://acceptance/checks/coop_talk_sign_check.gd")
const MENU: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const AT: Vector3 = Vector3(1.0, 0.0, -1.5)

var _voice: VoiceWiring = null
var _tone: Array[PackedByteArray] = []
var _said: int = 0
## The voices' own clock: frames here take less than their time.
var _voice_now: float = 5.0


func _open(preset: int, open_now: bool = true) -> String:
	var problem: String = super._open(preset, open_now)
	_voice = _main.get("voice")
	Talk._allow(_voice, true)
	_voice.clock = func() -> float: return _voice_now
	if _tone.is_empty():
		_tone = VoiceTone.frames(50)
	return problem


## Hosts, with two teammates, both at home.
func _open_with_two(preset: int = 1) -> String:
	var problem: String = _open(preset)
	return problem if problem != "" else _host_two()


## The pilot's own microphone hears a loud voice from here on; it is new in every
## lobby and game.
func _speak_up() -> void:
	_voice.capture.stop()
	_voice.capture = Talk.Spoken.new()


## `frames` frames in which those of `speaking` say a tone and the pilot holds `controls`.
func _talk(frames: int, speaking: Array[CoopLobbyGuest], controls: Dictionary = {}) -> void:
	for frame: int in frames:
		_said += 1
		_voice_now += AcceptanceBaseWalk.FRAME
		if _said % 2 == 0:
			for mate: CoopLobbyGuest in speaking:
				mate.speak(_tone[_said / 2 % _tone.size()])
		for mate: CoopLobbyGuest in _mates:
			mate.poll(_hub.coop._seconds)
		MENU.frame(_main, controls)
		OS.delay_usec(300)


## Has `mate` stand at `at` in the base of player `base`.
func _stand(mate: CoopLobbyGuest, base: int, at: Vector3 = AT) -> void:
	var head: Transform3D = Transform3D(Basis.IDENTITY, at)
	mate.lobby.poses.stand(base, head, head.translated(Vector3(-0.3, -0.4, 0.0)), head.translated(Vector3(0.3, -0.4, 0.0)))


## "" when teammate `id` is heard at `at` in the room, or with null on the radio.
func _heard(id: int, at: Variant) -> String:
	var player: AudioStreamPlayer3D = _voice.speakers.player_of(id) if _voice.speakers != null else null
	if player == null:
		return "teammate %d has no voice" % id
	if player.get_parent_node_3d() != _voice.speakers or _voice.speakers.get_parent() != _hub.room:
		return "the voices do not hang in the room"
	var radio: bool = at == null
	if _voice.on_radio.has(id) != radio:
		return "teammate %d is on the radio: %s" % [id, not radio]
	if not radio and player.position.distance_to(at) > 0.02:
		return "teammate %d is heard at %s, not %s" % [id, player.position, at]
	var sound: Array = [player.attenuation_model, player.max_distance, player.panning_strength, player.volume_db]
	var wanted: Array = [AudioStreamPlayer3D.ATTENUATION_DISABLED, 0.0, 0.0, _voice.speakers.radio_db] if radio \
		else [AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE, VoiceSpeakers.MAX_DISTANCE, 1.0, 0.0]
	return "" if sound == wanted else "teammate %d plays with %s, not %s" % [id, sound, wanted]


func _names() -> Array[String]:
	return _voice.who.sign.texts()
