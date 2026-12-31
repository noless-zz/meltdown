class_name VoiceWiring
extends RefCounted

## Co-op voice in the scene (MP-9, #2310): while this headset hosts a co-op
## game (`LocalSession.hosted`), the microphone goes out on the game connection
## while `VoiceTalkHold` says so, and every other player's voice plays from
## their ship, or on the radio once they are out of the mine (#3240). The net
## side (`NetVoice`, `VoiceInbox`) carries and mutes the frames; `VoiceCapture`
## and `VoiceSpeakers` turn them into sound. The microphone starts the first time the
## player talks, once the system allows it (`VoiceMicPermission`). Nothing here writes
## simulation state (MP-2): it reads ship copies and sends audio only.
##
## At the base a pilot talks with the team of their lobby in the same way (#3299): there
## `at_base` says who is heard from where, and a voice is numbered by lobby id. Each
## lobby and each game starts the microphone anew, so none depends on the one before.

const SPEAKERS_NAME: String = "VoiceSpeakers"
const MICROPHONE_NAME: String = "VoiceMicrophone"

var talk: VoiceTalkHold = VoiceTalkHold.new()
var permission: VoiceMicPermission = null
var capture: VoiceCapture = null
var speakers: VoiceSpeakers = null
## The microphone sign under the camera and what it says (#3271); no sign without a camera.
var sign: VoiceSign = null
var sign_state: VoiceSignState = null
## The names and marks of the pilots who are talking (#3272).
var who: VoiceWhoTalks = VoiceWhoTalks.new()
## The lobby at the base; its `hub` is the scene's to set.
var at_base: VoiceAtBase = VoiceAtBase.new()
## Frames handed to the game connection, or the lobby's.
var frames_sent: int = 0
## Ship, or lobby id at the base, -> frames heard from it and handed to the speakers.
var heard: Dictionary[int, int] = {}
## What the log says of the microphone, for this game.
var mic_log: VoiceMicLog = VoiceMicLog.new()
## Steady seconds; tests pass their own clock.
var clock: Callable = Callable(ClickHold, "steady_seconds")
## Ship -> where its voice was placed last, in the world's space; lobby id -> where in
## the room's at the base.
var places: Dictionary[int, Vector3] = {}
## The ships whose pilots are heard on the radio, as of the last frame.
var on_radio: Array[int] = []

var _world: Node3D = null
var _microphone: AudioStreamPlayer = null
## The game talked in, or the lobby at the base; never both.
var _coop: HostedCoop = null
var _team: CoopLobby = null
var _was_talking: bool = false


## Keeps `world`, the node whose space is the simulation's, for the voices, and
## hangs the talk sign and the names of who talks under `camera`.
func attach(world: Node3D, p_permission: VoiceMicPermission = null, camera: Node3D = null) -> void:
	_world = world
	var look: VoiceSignLook = VoiceSignLook.new()
	sign_state = VoiceSignState.new(look)
	sign = VoiceSign.hang_under(camera, look)
	who.attach(camera)
	permission = p_permission if p_permission != null else VoiceMicPermission.for_os(
			world.get_tree() if world.is_inside_tree() else null)


## Whether this frame's controls hold the microphone open.
func is_talking() -> bool:
	return (_coop != null or _team != null) and talk.talking


## Reads this frame's sampled `values` (after any open menu took them) and
## returns them for flying. While hosting, grips held to talk read released
## (`VoiceTalkHold`); otherwise `values` pass unchanged.
func hold(values: Dictionary, gripped: bool) -> Dictionary:
	return values if _coop == null else _read_talk(values, gripped)


## The same at the base, for what the base, its checklist and the menu then read (#3299).
## Nothing is gripped there, so the grips talk with every control scheme.
func hold_at_base(values: Dictionary) -> Dictionary:
	return values if _team == null else _read_talk(values, false)


func _read_talk(values: Dictionary, gripped: bool) -> Dictionary:
	if Input.is_physical_key_pressed(VoiceTalkHold.KEYBOARD_KEY):
		var buttons: Dictionary = values.get("buttons", {}).duplicate()
		buttons[VoiceTalkHold.KEYBOARD_BUTTON] = true
		values = values.duplicate()
		values["buttons"] = buttons
	return talk.read(values, gripped)


## Sends this player's voice and plays the others', placed at their ships as
## drawn this frame. Call after the session advanced.
func update(session: LocalSession) -> void:
	var team: CoopLobby = at_base.team()
	# The session keeps the game it flew, closed, while the pilot is back at the base.
	var coop: HostedCoop = null if at_base.is_open() else session.hosted
	if coop != _coop or team != _team:
		_switch_to(coop, team)
	if _team == null and (_coop == null or _coop.client == null):
		return
	_send_own_voice()
	_show_sign()
	_hear(_team.voice.inbox if _team != null else _coop.client.voice.inbox)
	if _team != null:
		_place_team()
		return
	places = voice_places(_coop.others.ships, session.previous_others(), session.current_others(),
			session.interpolation_fraction)
	var ears: Vector3 = WatchEye.heard_at(session.current_ship().position)
	_bring_close(pilots_out(_coop.client.sim, _coop.others.ships), ears)
	_place_voices()
	who.show(float(clock.call()), places, ears, _coop.others.ships, _ships_view())


## Mutes or unmutes `ship`'s voice for this player only (MP-9).
func mute(ship: int, muted: bool) -> void:
	if _coop == null or _coop.client == null:
		return
	_coop.client.voice.inbox.mute(ship, muted)
	if muted:
		_forget(ship)


## Ship number -> where its voice sits: the ship as `OtherShipsView` draws it,
## between `previous` and `current` (both in the order of `ships`).
static func voice_places(ships: Array[int], previous: Array[ShipState], current: Array[ShipState],
		fraction: float) -> Dictionary[int, Vector3]:
	var found: Dictionary[int, Vector3] = {}
	for index: int in mini(ships.size(), mini(previous.size(), current.size())):
		found[ships[index]] = OtherShipsView.pose_between(previous[index], current[index], fraction).origin
	return found


## Those of `ships` whose pilots have escaped or lost their ship, in the `agreed` game:
## a guess the host takes back must not move a voice (record 0021).
static func pilots_out(agreed: Sim, ships: Array[int]) -> Array[int]:
	return ships.filter(func(ship: int) -> bool:
		return ship < agreed.ships.size() and (agreed.ships[ship].escaped or agreed.ships[ship].is_destroyed()))


## A pilot who is out may be farther than a voice carries from where they left the
## mine, so the voices of `out` come to `ears`. A pilot who watches a teammate sits out
## the level as they do and hears them close by (#3200); any other has them on the radio.
func _bring_close(out: Array[int], ears: Vector3) -> void:
	for ship: int in out:
		places[ship] = ears
	on_radio = []
	if WatchEye.heard_ship() < 0:
		on_radio = out


## Plays what waits in `inbox`.
func _hear(inbox: VoiceInbox) -> void:
	for speaker: int in inbox.speaking():
		var packets: Array[PackedByteArray] = inbox.pop(speaker)
		heard[speaker] = heard.get(speaker, 0) + packets.size()
		if speakers != null:
			who.hear(speaker, speakers.feed(speaker, packets), float(clock.call()))


func _place_voices() -> void:
	if speakers == null:
		return
	for speaker: int in places:
		speakers.place(speaker, places[speaker], on_radio.has(speaker))


## The voices at the base. The Co-op station mutes in the lobby itself, so whoever is
## muted, or has left, is found here.
func _place_team() -> void:
	at_base.follow(_team)
	places = at_base.places
	on_radio = at_base.on_radio
	for speaker: int in heard:
		if not places.has(speaker):
			_forget(speaker)
	_place_voices()
	who.show_team(float(clock.call()), _team)


func _forget(speaker: int) -> void:
	who.forget(speaker)
	if speakers != null:
		speakers.forget(speaker)


## What `combat` draws the other ships with, or null in tests without it.
func _ships_view() -> OtherShipsView:
	return _world.get_node_or_null(OtherShipsView.NODE_NAME) as OtherShipsView if _world != null else null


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
			if at_base.speak(frame[1]) if _team != null else _coop.client.speak(frame[1]):
				frames_sent += 1
	mic_log.read(talking, capture.encoded, _why_silent(), float(clock.call()))


## The sign says what became of the voice this frame. Only a co-op game or lobby comes here;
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


func _switch_to(coop: HostedCoop, team: CoopLobby) -> void:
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
	places = {}
	on_radio = []
	if _coop != null:
		who.clear(_coop.others.ships, _ships_view())
	elif _team != null:
		who.clear([] as Array[int], null)
	_coop = coop
	_team = team
	talk.talking = false
	if sign_state != null:
		sign_state.clear()
		if sign != null:
			sign.show_state(sign_state)
	if (coop == null and team == null) or _world == null:
		return
	speakers = VoiceSpeakers.new()
	speakers.name = SPEAKERS_NAME
	(at_base.room() if team != null and at_base.room() != null else _world).add_child(speakers)
	capture = VoiceCapture.new()
	if capture.available:
		# Its stream is set, and the microphone started, the first time the player talks.
		_microphone = AudioStreamPlayer.new()
		_microphone.name = MICROPHONE_NAME
		_world.add_child(_microphone)
