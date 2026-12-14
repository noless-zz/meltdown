class_name VoiceWiring
extends RefCounted

## Co-op voice in the scene (MP-9, #2310): while this headset hosts a co-op
## game (`LocalSession.hosted`), the microphone goes out on the game connection
## while `VoiceTalkHold` says so, and every other player's voice plays from
## their ship. The net side (`NetVoice`, `VoiceInbox`) carries and mutes the
## frames; `VoiceCapture` and `VoiceSpeakers` turn them into sound. Nothing here
## writes simulation state (MP-2): it reads ship copies and sends audio only.

var talk: VoiceTalkHold = VoiceTalkHold.new()
var capture: VoiceCapture = null
var speakers: VoiceSpeakers = null
## Whether this frame's controls hold the microphone open.
var talking: bool = false
## Frames handed to the game connection.
var frames_sent: int = 0

var _world: Node3D = null
var _microphone: AudioStreamPlayer = null
var _coop: HostedCoop = null


## Keeps `world`, the node whose space is the simulation's, for the voices.
func attach(world: Node3D) -> void:
	_world = world


## Reads this frame's sampled `values` (after any open menu took them).
func hold(values: Dictionary, gripped: bool) -> void:
	if Input.is_physical_key_pressed(VoiceTalkHold.KEYBOARD_KEY):
		var buttons: Dictionary = values.get("buttons", {}).duplicate()
		buttons[VoiceTalkHold.KEYBOARD_BUTTON] = true
		values = values.duplicate()
		values["buttons"] = buttons
	talking = talk.is_talking(values, gripped)


## Sends this player's voice and plays the others', placed at their ships as
## drawn this frame. Call after the session advanced.
func update(session: LocalSession) -> void:
	if session.hosted != _coop:
		_switch_to(session.hosted)
	if capture == null or _coop.client == null:
		return
	capture.talking = talking
	for frame: Array in capture.take_frames():
		if _coop.client.speak(frame[1]):
			frames_sent += 1
	var inbox: VoiceInbox = _coop.client.voice.inbox
	for ship: int in inbox.speaking():
		speakers.feed(ship, inbox.pop(ship))
	var places: Dictionary[int, Vector3] = voice_places(_coop.others.ships, session.previous_others(),
			session.current_others(), session.interpolation_fraction)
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
	var places: Dictionary[int, Vector3] = {}
	for index: int in mini(ships.size(), mini(previous.size(), current.size())):
		places[ships[index]] = OtherShipsView.pose_between(previous[index], current[index], fraction).origin
	return places


func _switch_to(coop: HostedCoop) -> void:
	if speakers != null:
		speakers.queue_free()
		speakers = null
	if _microphone != null:
		_microphone.queue_free()
		_microphone = null
	capture = null
	_coop = coop
	if coop == null or _world == null:
		return
	speakers = VoiceSpeakers.new()
	speakers.name = "VoiceSpeakers"
	_world.add_child(speakers)
	capture = VoiceCapture.new()
	if capture.available:
		_microphone = AudioStreamPlayer.new()
		_microphone.name = "VoiceMicrophone"
		_microphone.stream = AudioStreamMicrophone.new()
		_world.add_child(_microphone)
		capture.start(_microphone)
