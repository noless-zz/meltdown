extends SceneTree

## Run by `test_voice_every_level.gd` in a process of its own, since a player only
## sounds inside a running scene tree, which the unit tests do not have (#3270).
## `VoiceWiring` goes through the lobbies at the base (#3299) and the games of an evening
## while a tone plays into the talk microphone's bus, and one line says what each of them
## encoded. The microphone itself is a stand-in for the engine's one switch: headless
## there is no input device.

const GAME_LINE: String = "VOICE GAME"
const BASE_LINE: String = "VOICE BASE"
const GAMES: Array[String] = ["base", "level 1", "level 2", "base again", "second run", "rejoined"]
## Those that are a lobby at the base.
const LOBBIES: Array[String] = ["base", "base again"]
## The one before which the pilot is back at the base alone, the last game still in the session.
const AFTER_GAME: String = "base again"
const TALK_SECONDS: float = 0.6
const TONE_HZ: int = 441
const RATE: int = 44100

var _voice: VoiceWiring = VoiceWiring.new()
var _session: LocalSession = LocalSession.new()
var _hub: HubWiring = HubWiring.new()
var _world: Node3D = Node3D.new()
## The engine's switch for every microphone player at once.
var _input_on: bool = false


func _initialize() -> void:
	root.add_child(_world)
	await process_frame  # A player started before the first frame stays silent.
	_voice.attach(_world, VoiceMicPermission.new(func() -> bool: return true, func() -> bool: return true))
	_voice.at_base.hub = _hub
	var before: WeakRef = null
	for game: String in GAMES:
		if game == AFTER_GAME:
			_open_base()
			_voice.update(_session)
			await process_frame
			print("%s %s" % [BASE_LINE, JSON.stringify({"encoders": _encoders_on_bus(),
				"old_encoder_gone": before.get_ref() == null})])
		if LOBBIES.has(game):
			_open_base()
			_hub.coop.lobby = _lobby()
		else:
			_hub.close()
			_session.hosted = HostedCoop.new()
			_session.hosted.client = NetClient.new(Sim.new(1, 2))
		_voice.update(_session)
		var said: Dictionary = await _talk()
		said["game"] = game
		said["old_encoder_gone"] = before == null or before.get_ref() == null
		before = weakref(_voice.capture.encoder)
		print("%s %s" % [GAME_LINE, JSON.stringify(said)])
	_hub.panel.free()
	quit()


func _open_base() -> void:
	if not _hub.is_open():
		_hub.open_for(RunWiring.new(7, null, Callable(), "", false))


## One with a teammate in it, whom nothing reaches.
func _lobby() -> CoopLobby:
	var lobby: CoopLobby = CoopLobby.new()
	for id: int in [1, 2]:
		lobby.players.append(CoopLobbyPlayer.new(id, "Pilot %d" % id))
	lobby.my_id = 1
	return lobby


## Talks for `TALK_SECONDS`, with a remark that ends half way.
func _talk() -> Dictionary:
	_voice.capture.input_switch = func(on: bool) -> void: _input_on = on
	var tone: AudioStreamPlayer = _tone()
	_voice.talk.talking = true
	var loudest: float = 0.0
	var remark_ends: bool = true
	var off_frames: int = 0
	var started_ms: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - started_ms < TALK_SECONDS * 1000.0:
		if remark_ends and Time.get_ticks_msec() - started_ms > TALK_SECONDS * 500.0:
			remark_ends = false
			_input_on = false
		loudest = maxf(loudest, _voice.capture.encoder.call("chunk_max", false, false))
		_voice.update(_session)
		off_frames += 0 if _input_on else 1
		await process_frame
	_voice.talk.talking = false
	tone.free()
	return {"encoded": _voice.capture.encoded, "loudest": loudest, "off_frames": off_frames,
		"encoders": _encoders_on_bus()}


func _encoders_on_bus() -> int:
	return AudioServer.get_bus_effect_count(AudioServer.get_bus_index(VoiceCapture.BUS_NAME))


func _tone() -> AudioStreamPlayer:
	var samples: PackedByteArray = PackedByteArray()
	samples.resize(RATE * 2)
	for index: int in RATE:
		samples.encode_s16(index * 2, int(16000.0 * sin(TAU * TONE_HZ * index / RATE)))
	var wave: AudioStreamWAV = AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = samples
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = wave
	_world.add_child(player)
	# The bus is made when the microphone starts, on the first frame of the first game.
	_voice.update(_session)
	player.bus = VoiceCapture.BUS_NAME
	player.play()
	return player
