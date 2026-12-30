extends RefCounted

## The co-op lobby carries voice (#3297, MP-9, MP-7, MP-11, COOP-7), over 127.0.0.1, on
## one network and by room code. The time is the test's own: a step is a frame of 1/72 s.

const Poses := preload("res://tests/test_coop_lobby_poses.gd")
const FRAME_S: float = Poses.FRAME_S
## One 20 ms Opus frame at the capture's bitrate.
const OPUS_BYTES: int = VoiceCapture.BITRATE / 8 / VoiceMessages.FRAMES_PER_SECOND
const CLIENT_LIMIT_KBPS: float = 128.0
const HOST_LIMIT_KBPS: float = 512.0

## What was heard: by listener's id, then by speaker's id, the packets in order.
var _heard: Dictionary[int, Dictionary] = {}


func test_three_pilots_one_by_code_one_muted() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = Poses._open(party, [false, true])
	var all: Array[CoopLobby] = party.lobbies()
	_heard.clear()
	if problem == "":
		all[0].voice.inbox.mute(2, true)  # The host's own choice: player 3 still hears player 2.
		all[2].voice.inbox.mute(1, true)
		_talk(party, [1, 2, 3], 1.0)
		_drain(party)
		problem = _hears({1: [3], 2: [1, 3], 3: [2]}, 50)
	if problem == "":
		all[0].voice.inbox.mute(2, false)
		_heard.clear()
		_talk(party, [2], 0.5)
		_drain(party)
		problem = _hears({1: [2], 3: [2]}, 25)
	party.stop()
	return problem


## Everyone in one base and moving too, by what really left each socket.
func test_four_talking_and_moving_stay_inside_the_rates() -> String:
	for by_code: bool in [false, true]:
		var party: CoopLobbyParty = CoopLobbyParty.new()
		var problem: String = Poses._open(party, [by_code, by_code, by_code])
		if problem == "":
			_talk(party, [1, 2, 3, 4], 1.0, 1)
			_drain(party)
			Poses._bytes(party, by_code)
			_heard.clear()
			_talk(party, [1, 2, 3, 4], 5.0, 1)
			var sent: Array[int] = Poses._bytes(party, by_code)
			_drain(party)
			var rates: PackedStringArray = PackedStringArray()
			for index: int in sent.size():
				var kbps: float = sent[index] * 8.0 / 5.0 / 1000.0
				rates.append("%.1f" % kbps)
				if problem == "" and (kbps >= (HOST_LIMIT_KBPS if index == 0 else CLIENT_LIMIT_KBPS) or kbps < 15.0):
					problem = "player %d sends %.1f kbps" % [index + 1, kbps]
			print("  lobby voice, by code %s: %s kbps" % [by_code, ", ".join(rates)])
			if problem == "":
				problem = _hears({1: [2, 3, 4], 2: [1, 3, 4], 3: [1, 2, 4], 4: [1, 2, 3]}, 250)
			if problem == "" and party.host.lobby.voice.net.over_budget > 0:
				problem = "the host dropped %d frames of normal talkers" % party.host.lobby.voice.net.over_budget
			if problem == "" and party.service.budget.dropped > 0:
				problem = "the room server dropped %d packets" % party.service.budget.dropped
		party.stop()
		if problem != "":
			return "by code %s: %s" % [by_code, problem]
	return ""


## Counted in polls, as the machine's own speed says nothing.
func test_ready_marks_cards_and_the_launch_are_as_quick_while_four_talk() -> String:
	for by_code: bool in [false, true]:
		var quiet: Array[int] = []
		var talking: Array[int] = []
		for talk: bool in [false, true]:
			var problem: String = _time_messages(by_code, talking if talk else quiet, talk)
			if problem != "":
				return "by code %s, talking %s: %s" % [by_code, talk, problem]
		print("  polls for 11 ready marks, 3 cards, a launch, by code %s: quiet %s, talking %s" % [by_code, quiet, talking])
		for index: int in quiet.size():
			if talking[index] > quiet[index] * 1.5 + 5:
				return "by code %s: %s polls while quiet, %s while four talk" % [by_code, quiet, talking]
	return ""


func test_nobody_speaks_as_another_floods_the_rest_or_breaks_the_lobby() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = Poses._open(party, [false, false])
	_heard.clear()
	if problem == "":
		var peer: ENetPacketPeer = party.guests[0]._host
		for bytes: PackedByteArray in [PackedByteArray([VoiceMessages.TYPE_VOICE]),
				PackedByteArray([VoiceMessages.TYPE_VOICE, 1, 0, 0]), VoiceMessages.encode(3, 7, PackedByteArray([42]))]:
			peer.send(NetVoice.CHANNEL, bytes, NetVoice.FLAGS)
		_drain(party)
		if _heard.get(1, {}) != {2: [PackedByteArray([42])]} or _heard.get(3, {}) != {2: [PackedByteArray([42])]}:
			problem = "player 2 as player 3 was heard as %s" % _heard
	if problem == "":
		_heard.clear()
		for frame: int in 300:  # Six seconds of voice at one moment.
			party.guests[0].speak(_opus(2, frame))
		_drain(party)
		var burst: int = (_heard[1][2] as Array).size()
		if burst > NetVoice.BURST_FRAMES * 3 or (_heard[3][2] as Array).size() != burst:
			problem = "of a flood the host heard %d frames and player 3 %d" % [burst, (_heard[3][2] as Array).size()]
	if problem == "":
		_heard.clear()
		var stranger: ENetConnection = ENetConnection.new()
		stranger.create_host(1, NetVoice.CHANNELS)
		var door: ENetPacketPeer = stranger.connect_to_host("127.0.0.1", party.host.port, NetVoice.CHANNELS)
		for frame: int in 60:  # Connected, but never asks to join.
			stranger.service(0)
			if door.get_state() == ENetPacketPeer.STATE_CONNECTED:
				door.send(NetVoice.CHANNEL, VoiceMessages.encode(2, 5000 + frame, _opus(2, frame)), NetVoice.FLAGS)
			_step(party)
		if door.get_state() != ENetPacketPeer.STATE_CONNECTED or _heard != {1: {}, 2: {}, 3: {}}:
			problem = "a stranger in state %d was heard: %s" % [door.get_state(), _heard]
		stranger.destroy()
	if problem == "" and (party.guests.any(func(guest: CoopLobbyGuest) -> bool: return not guest.is_in())
			or party.host.lobby.players.size() != 3):
		problem = "somebody lost their place: %s" % party.describe()
	party.stop()
	return problem


func test_no_voice_alone_from_those_who_left_or_after_the_launch() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = party.open()
	if problem == "" and party.host.speak(_opus(1, 0)):
		problem = "a host alone in the lobby spoke"
	party.stop()
	party = CoopLobbyParty.new()
	if problem == "":
		problem = Poses._open(party, [false, false])
	if problem == "":
		for bad: PackedByteArray in [PackedByteArray(), CoopLobbyParty.plain(1, VoiceMessages.MAX_OPUS_BYTES + 1)]:
			if party.host.speak(bad) or party.guests[0].speak(bad):
				problem = "%d bytes went as a voice frame" % bad.size()
		party.guests[0].speak(_opus(2, 0))
		var inbox: VoiceInbox = party.host.lobby.voice.inbox
		if problem == "" and not party.until(func() -> bool: return inbox.speaking().has(2)):
			problem = "player 2 was not heard"
		party.guests[0].stop()
		party.guests.remove_at(0)
		if problem == "" and not party.until(func() -> bool: return party.lobbies().all(
				func(lobby: CoopLobby) -> bool: return lobby.players.size() == 2)):
			problem = "player 2 never left"
		if problem == "" and not inbox.speaking().is_empty():
			problem = "the voice of a player who left still waits"
		var late_word: PackedByteArray = VoiceMessages.encode(2, 9, PackedByteArray([1]))
		if problem == "" and (not party.guests[0].lobby.voice.hear(party.guests[0].lobby, late_word)
				or not party.guests[0].lobby.voice.inbox.speaking().is_empty()):
			problem = "a late word of a player who left waits to be played"
	if problem == "":
		var late: ENetPacketPeer = party.guests[0]._host
		var third: CoopLobbyGuest = party.join(PackedByteArray())
		party.until(func() -> bool: return third.is_in())
		party.host.set_ready(true)
		party.guests[0].set_ready(true)
		third.set_ready(true)
		party.until(func() -> bool: return party.host.lobby.launch_problem() == "")
		party.host.launch(1, 2)
		var inbox: VoiceInbox = party.host.lobby.voice.inbox
		var sent: int = party.host.lobby.voice.net.sent
		late.send(NetVoice.CHANNEL, VoiceMessages.encode(0, 1, PackedByteArray([1])), NetVoice.FLAGS)
		var spoke: bool = party.host.speak(_opus(1, 1))
		party.until(func() -> bool: return party.guests[0].lobby.launched != null)
		Poses._run(party, 0.2)
		party.guests[0].lobby.voice.hear(party.guests[0].lobby, VoiceMessages.encode(1, 1, PackedByteArray([1])))
		if spoke or party.guests[0].speak(_opus(3, 1)) or not inbox.speaking().is_empty() \
				or not party.guests[0].lobby.voice.inbox.speaking().is_empty():
			problem = "there was voice in the lobby after the launch"
		elif party.host.lobby.voice.net.sent != sent:
			problem = "the host passed voice on after the launch"
	party.stop()
	return problem


## By lobby id before the launch and by ship after it, which differ once somebody left.
func test_the_stations_mute_holds_in_the_lobby_and_in_the_game() -> String:
	var station: CoopStation = CoopStation.new(func() -> String: return CoopLobbyParty.ship())
	station.lobby = CoopLobby.new()
	for name: String in ["Ada", "Bo", "Cy"]:
		station.lobby.join(name, CoopLobbyParty.ship())
	station.lobby.my_id = 1
	station.lobby.leave(2)
	var inbox: VoiceInbox = station.lobby.voice.inbox
	station.press(CoopStationRows.MUTE + "3")
	if not inbox.is_muted(3) or station.muted_ships() != ([1] as Array[int]):
		return "player 3 muted in the lobby: %s, in the game: ships %s" % [inbox.is_muted(3), station.muted_ships()]
	station.press(CoopStationRows.MUTE + "3")
	return "" if not inbox.is_muted(3) and station.muted_ships().is_empty() else "player 3 stays muted"


## Puts into `polls` how many it took for eleven changes of a ready mark to reach
## everyone, for the cards of three joiners, and for the launch.
func _time_messages(by_code: bool, polls: Array[int], talk: bool) -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = Poses._open(party, [by_code, by_code, by_code])
	if problem != "":
		party.stop()
		return problem
	var marks: int = 0
	for mark: int in 11:  # The last one leaves player 4 ready.
		var ready: bool = mark % 2 == 0
		party.guests[2].set_ready(ready)
		marks += _polls_until(party, talk, func() -> bool: return party.lobbies().all(
			func(lobby: CoopLobby) -> bool: return lobby.find(4).ready == ready))
	polls.append(marks)
	for guest: CoopLobbyGuest in party.guests:
		guest.offer_card(CoopLobbyParty.plain(guest.lobby.my_id, 900))
	polls.append(_polls_until(party, talk, func() -> bool: return party.lobbies().all(func(lobby: CoopLobby) -> bool:
		return [2, 3, 4].all(func(id: int) -> bool: return lobby.cards.state(id) != CoopLobbyCards.WAITING))))
	party.host.set_ready(true)
	party.guests[0].set_ready(true)
	party.guests[1].set_ready(true)
	_polls_until(party, talk, func() -> bool: return party.host.lobby.launch_problem() == "")
	party.host.launch(1, 2)
	polls.append(_polls_until(party, talk, func() -> bool: return party.lobbies().all(
		func(lobby: CoopLobby) -> bool: return lobby.launched != null)))
	if talk and party.host.lobby.voice.net.sent == 0:
		problem = "nobody talked"
	if polls.max() >= CoopLobbyParty.TRIES:
		problem = "something never came: %s" % [polls]
	party.stop()
	return problem


## Polls everyone, who all `talk` a frame each time, until `done`: how often.
func _polls_until(party: CoopLobbyParty, talk: bool, done: Callable) -> int:
	var polls: int = 0
	while polls < CoopLobbyParty.TRIES and not done.call():
		if talk:
			_say(party, [1, 2, 3, 4], polls)
		party.step()
		polls += 1
		OS.delay_msec(1)
	return polls


## The players `speakers` talk for `seconds` as real talkers do, 50 frames a second, and
## everyone moves in the base of player `base` if that is not 0.
func _talk(party: CoopLobbyParty, speakers: Array[int], seconds: float, base: int = 0) -> void:
	var spoken: int = 0
	for frame: int in ceili(seconds / FRAME_S):
		while spoken < roundi((frame + 1) * FRAME_S * VoiceMessages.FRAMES_PER_SECOND):
			_say(party, speakers, spoken)
			spoken += 1
		if base != 0:
			for lobby: CoopLobby in party.lobbies():
				Poses._stand(lobby, base, sin(party.now * 3.0 + lobby.my_id))
		_step(party)


func _say(party: CoopLobbyParty, speakers: Array[int], frame: int) -> void:
	if speakers.has(1):
		party.host.speak(_opus(1, frame))
	for guest: CoopLobbyGuest in party.guests:
		if speakers.has(guest.lobby.my_id):
			guest.speak(_opus(guest.lobby.my_id, frame))


## Lets what is on its way arrive.
func _drain(party: CoopLobbyParty) -> void:
	for frame: int in 30:
		_step(party)


func _step(party: CoopLobbyParty) -> void:
	party.step()
	for lobby: CoopLobby in party.lobbies():
		var heard: Dictionary = _heard.get_or_add(lobby.my_id, {})
		for id: int in lobby.voice.inbox.speaking():
			(heard.get_or_add(id, []) as Array).append_array(lobby.voice.inbox.pop(id))
	OS.delay_msec(1)


## "" when each listener of `wanted` heard just those speakers, all `count` frames of
## each, in order and in the speaker's own words.
func _hears(wanted: Dictionary, count: int) -> String:
	for listener: int in wanted:
		var heard: Dictionary = _heard.get(listener, {})
		var speakers: Array = heard.keys()
		speakers.sort()
		if speakers != wanted[listener]:
			return "player %d heard players %s, not %s" % [listener, speakers, wanted[listener]]
		for speaker: int in speakers:
			var packets: Array = heard[speaker]
			if packets.size() != count:
				return "player %d heard %d of player %d's %d frames" % [listener, packets.size(), speaker, count]
			for frame: int in count:
				if packets[frame] != _opus(speaker, frame):
					return "player %d heard another frame %d from player %d" % [listener, frame, speaker]
	return ""


static func _opus(speaker: int, frame: int) -> PackedByteArray:
	var opus: PackedByteArray = CoopLobbyParty.plain(speaker, OPUS_BYTES)
	opus.encode_u16(1, frame)
	return opus
