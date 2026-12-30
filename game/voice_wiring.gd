class_name VoiceWiring
extends RefCounted

## Co-op voice in the scene (MP-9, #2310): while this headset hosts a co-op
## game (`LocalSession.hosted`), the microphone goes out on the game connection
## while `VoiceTalkHold` says so, and every other player's voice plays from
## their ship. The net side (`NetVoice`, `VoiceInbox`) carries and mutes the
## frames; `VoiceCapture` and `VoiceSpeakers` turn them into sound. The
## microphone starts the first time the player talks, once the system allows it
## (`VoiceMicPermission`). Nothing here writes simulation state (MP-2): it
## reads ship copies and sends audio only.

const SPEAKERS_NAME: String = "VoiceSpeakers"
const MICROPHONE_NAME: String = "VoiceMicrophone"

var talk: VoiceTalkHold = VoiceTalkHold.new()
var permission: VoiceMicPermission = null
var capture: VoiceCapture = null
var speakers: VoiceSpeakers = null
## The microphone sign under the camera and what it says (#3271); no sign without a camera.
var sign: VoiceSign = null
var sign_state: VoiceSignState = null
## Frames handed to the game connection.
var frames_sent: int = 0
## Ship -> frames heard from it and handed to the speakers.
var heard: Dictionary[int, int] = {}
## What the log says of the microphone, for this game.
var mic_log: VoiceMicLog = VoiceMicLog.new()
## Steady seconds; tests pass their own clock.
var clock: Callable = Callable(ClickHold, "steady_seconds")
## Ship -> where its voice was placed last, in the world's space.
var places: Dictionary[int, Vector3] = {}

var _world: Node3D = null
var _microphone: AudioStreamPlayer = null
var _coop: HostedCoop = null
var _was_talking: bool = false


## Keeps `world`, the node whose space is the simulation's, for the voices, and
## hangs the talk sign under `camera`.
func attach(world: Node3D, p_permission: VoiceMicPermission = null, camera: Node3D = null) -> void:
	_world = world
	var look: VoiceSignLook = VoiceSignLook.new()
	sign_state = VoiceSignState.new(look)
	sign = VoiceSign.hang_under(camera, look)
	permission = p_permission if p_permission != null else VoiceMicPermission.for_os(
			world.get_tree() if world.is_inside_tree() else null)


## Whether this frame's controls hold the microphone open.
func is_talking() -> bool:
	return _coop != null and talk.talking


## Reads this frame's sampled `values` (after any open menu took them) and
## returns them for flying. While hosting, grips held to talk read released
## (`VoiceTalkHold`); otherwise `values` pass unchanged.
func hold(values: Dictionary, gripped: bool) -> Dictionary:
	if _coop == null:
		return values
	if Input.is_physical_key_pressed(VoiceTalkHold.KEYBOARD_KEY):
		var buttons: Dictionary = values.get("buttons", {}).duplicate()
		buttons[VoiceTalkHold.KEYBOARD_BUTTON] = true
		values = values.duplicate()
		values["buttons"] = buttons
	return talk.read(values, gripped)


## Sends this player's voice and plays the others', placed at their ships as
## drawn this frame. Call after the session advanced.
func update(session: LocalSession) -> void:
	if session.hosted != _coop:
		_switch_to(session.hosted)
	if _coop == null or _coop.client == null:
		return
	_send_own_voice()
	_show_sign()
	var inbox: VoiceInbox = _coop.client.voice.inbox
	for ship: int in inbox.speaking():
		var packets: Array[PackedByteArray] = inbox.pop(ship)
		heard[ship] = heard.get(ship, 0) + packets.size()
		if speakers != null:
			speakers.feed(ship, packets)
	places = voice_places(_coop.others.ships, session.previous_others(), session.current_others(),
			session.interpolation_fraction)
	_sit_with_the_watcher(session.current_others())
	if speakers != null:
		for ship: int in places:
			speakers.place(ship, places[ship])


## Mutes or unmutes `ship`'s voice for this player only (MP-9).
func mute(ship: int, muted: bool) -> void:
	if _coop == null or _coop.client == null:
		return
	_coop.client.voice.inbox.mute(ship, muted)
	if muted and speakers != null:
		speakers.forget(ship)


## Ship number -> where its voice sits: the ship as `OtherShipsView` draws it,
## between `previous` and `current` (both in the order of `ships`).
static func voice_places(ships: Array[int], previous: Array[ShipState], current: Array[ShipState],
		fraction: float) -> Dictionary[int, Vector3]:
	var found: Dictionary[int, Vector3] = {}
	for index: int in mini(ships.size(), mini(previous.size(), current.size())):
		found[ships[index]] = OtherShipsView.pose_between(previous[index], current[index], fraction).origin
	return found


## While a teammate is watched the ears are at that ship (#3200), which may be
## farther than a voice carries from where the others who are out left the mine.
## They sit out the level as the watcher does, so they are heard close by.
func _sit_with_the_watcher(others: Array[ShipState]) -> void:
	if WatchEye.heard_ship() < 0:
		return
	for index: int in mini(_coop.others.ships.size(), others.size()):
		if others[index].escaped or others[index].is_destroyed():
			places[_coop.others.ships[index]] = WatchEye.heard_at(Vector3.ZERO)


func _send_own_voice() -> void:
	var talking: bool = talk.talking
	if _was_talking and not talking and permission != null:
		permission.released()
	_was_talking = talking
	if capture == null:
		return
	if _microphone_runs(talking):
		capture.keep_on()
		capture.talking = talking
		for frame: Array in capture.take_frames():
			if _coop.client.speak(frame[1]):
				frames_sent += 1
	mic_log.read(talking, capture.encoded, _why_silent(), float(clock.call()))


## The sign says what became of the voice this frame. Only a co-op game comes here;
## `_switch_to` clears it as one ends.
func _show_sign() -> void:
	if sign_state == null:
		return
	sign_state.read(talk.talking, talk.always_open, frames_sent, capture.loudest if capture != null else 0.0,
			_trouble(), float(clock.call()))
	if sign != null:
		sign.show_state(sign_state)


## Why no frame can leave at all, for the sign, or "".
func _trouble() -> String:
	if capture == null or not capture.available:
		return VoiceSignState.NO_VOICE
	if _microphone.stream != null or permission == null:
		return ""
	match permission.state:
		VoiceMicPermission.REFUSED:
			return VoiceSignState.CLOSED if permission.closed else VoiceSignState.REFUSED
		VoiceMicPermission.GRANTED:
			return ""
	return VoiceSignState.ASKED


## Whether the microphone plays into the encoder; starts it once it is allowed.
func _microphone_runs(talking: bool) -> bool:
	if not capture.available:
		return false
	if _microphone.stream == null:
		if permission == null or not permission.allows(talking):
			return false
		_microphone.stream = AudioStreamMicrophone.new()
		capture.start(_microphone)
		mic_log.started()
	return true


## Why no frame may come, for the log.
func _why_silent() -> String:
	if not capture.available:
		return "this build has no voice"
	if _microphone.stream == null:
		return "microphone permission: %s" % (permission.state if permission != null else "unknown")
	return "the microphone runs, but nothing reaches the encoder"


func _switch_to(coop: HostedCoop) -> void:
	if speakers != null:
		speakers.queue_free()
		speakers = null
	if _microphone != null:
		_microphone.queue_free()
		_microphone = null
	if capture != null:
		capture.stop()
	capture = null
	mic_log = VoiceMicLog.new()
	heard.clear()
	places.clear()
	_coop = coop
	talk.talking = false
	if sign_state != null:
		sign_state.clear()
		if sign != null:
			sign.show_state(sign_state)
	if coop == null or _world == null:
		return
	speakers = VoiceSpeakers.new()
	speakers.name = SPEAKERS_NAME
	_world.add_child(speakers)
	capture = VoiceCapture.new()
	if capture.available:
		# Its stream is set, and the microphone started, the first time the player talks.
		_microphone = AudioStreamPlayer.new()
		_microphone.name = MICROPHONE_NAME
		_world.add_child(_microphone)
