extends RefCounted

## Voice through the relay (MP-9, MP-4, #2310, #2295): the room-code server
## knows nothing of ENet channels, so the bridges carry each packet's channel
## themselves (`RelayFrames`). Two relayed joiners and the host's own player;
## a joiner talks and the others hear it from its ship, while the game keeps
## its step. Over real ENet sockets on 127.0.0.1.

const Session := preload("res://tests/test_relay_session.gd")
const FRAMES: int = 25
const TIME_LIMIT_MSEC: int = 30000

var _rig: Session = Session.new()


func test_a_relayed_joiner_is_heard_by_the_host_player_and_the_other_joiner() -> String:
	var problem: Array[String] = [""]
	var game: Session.Relayed = _rig._start(2, true, problem)
	if problem[0] == "" and not _rig._run_until(game, _have_ships.bind(game)):
		problem[0] = "the players never got their ships"
	if problem[0] == "":
		problem[0] = _talk(game)
	if problem[0] == "":
		problem[0] = _rig._errors(game)
	game.stop()
	return problem[0]


func test_a_frame_keeps_its_channel_and_a_late_phase_is_dropped() -> String:
	var packet: PackedByteArray = PackedByteArray([7, 8, 9])
	var framed: PackedByteArray = RelayFrames.wrap(1, NetVoice.CHANNEL, packet)
	var unwrapped: Dictionary = RelayFrames.unwrap(framed)
	if framed.size() != packet.size() + RelayFrames.HEADER_SIZE:
		return "the header is %d bytes" % (framed.size() - packet.size())
	if unwrapped["phase"] != 1 or unwrapped["channel"] != NetVoice.CHANNEL or unwrapped["packet"] != packet:
		return "unwrapped %s" % unwrapped
	if not RelayFrames.unwrap(PackedByteArray()).has("error"):
		return "an empty packet passed as a frame"
	if RelayFrames.flags_for(NetVoice.CHANNEL) != NetVoice.FLAGS or RelayFrames.flags_for(0) != ENetPacketPeer.FLAG_RELIABLE:
		return "voice or the game is passed on with the wrong flags"
	return ""


func _have_ships(game: Session.Relayed) -> bool:
	return game.own.own_ship >= 0 and game.clients.all(func(client: NetClient) -> bool: return client.own_ship >= 0)


## Joiner 0 speaks `FRAMES` frames; the host's own player and joiner 1 must
## each hear them all from joiner 0's ship.
func _talk(game: Session.Relayed) -> String:
	var talker: NetClient = game.clients[0]
	var frame: PackedByteArray = PackedByteArray()
	frame.resize(VoiceCapture.BITRATE / 8 / VoiceMessages.FRAMES_PER_SECOND)
	frame.fill(0x33)
	var listeners: Array[NetClient] = [game.own, game.clients[1]]
	var heard: Array[int] = [0, 0]
	var spoken: int = 0
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while heard.min() < FRAMES:
		if Time.get_ticks_msec() > deadline:
			return "%d frames spoken, heard %s, %d over the host's budget" % [spoken, heard, game.host.voice.over_budget]
		if spoken < FRAMES and talker.speak(frame):
			spoken += 1
		if game.poll() == 0:
			OS.delay_usec(200)
		for index: int in listeners.size():
			heard[index] += listeners[index].voice.inbox.pop(talker.own_ship).size()
	return ""
