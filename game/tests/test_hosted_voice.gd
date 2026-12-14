extends RefCounted

## Voice in a hosted co-op game (MP-9, MP-7, #2310): the headset that hosts
## talks at one talker's rate through `HostedCoop.tick`, over real ENet sockets
## on 127.0.0.1, and the host passes every frame on to the three bots. The
## host's per-speaker budget refills only on time handed to `NetHost.poll`, so
## this fails if `HostedCoop` stops passing each tick's milliseconds.

const Hosted := preload("res://tests/test_hosted_coop.gd")
const TALK_TICKS: int = 180
const TIME_LIMIT_MSEC: int = 30000
const DRAIN_ROUNDS: int = 40

var _rig: Hosted = Hosted.new()


func test_the_hosting_player_talks_through_hosted_ticks_without_drops() -> String:
	var coop: HostedCoop = HostedCoop.new()
	var problem: String = coop.start(_rig._header(), Hosted.HostPilot.new(0), _rig._bots())
	var spoken: int = 0
	if problem.is_empty():
		var frame: PackedByteArray = PackedByteArray()
		frame.resize(VoiceCapture.BITRATE / 8 / VoiceMessages.FRAMES_PER_SECOND)
		frame.fill(0x5a)
		var start: int = coop.sim().tick
		var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
		var ticks: int = 0
		while ticks < TALK_TICKS and problem.is_empty():
			if Time.get_ticks_msec() > deadline:
				problem = "%d talking ticks did not finish in time" % TALK_TICKS
			elif coop.tick():
				ticks += 1
				# 50 frames a second at 60 ticks: the rate a real talker sends.
				while spoken < (ticks * VoiceMessages.FRAMES_PER_SECOND) / NetMeter.TICKS_PER_SECOND:
					if not coop.client.speak(frame):
						problem = "the hosting player could not speak at tick %d" % (start + ticks)
					spoken += 1
			else:
				OS.delay_usec(200)
		_drain(coop)
	if problem.is_empty():
		problem = coop.problems()
	var passed: int = coop.host.voice.sent / (Hosted.PLAYERS - 1) if coop.host != null else 0
	var heard: int = 0
	for bot: NetBot in coop.bots:
		heard += bot.voice_heard
	print("  hosted voice: %d spoken, %d passed on, %d dropped, bots heard %d" % [spoken, passed,
			coop.host.voice.over_budget if coop.host != null else -1, heard])
	if problem.is_empty() and spoken < TALK_TICKS * VoiceMessages.FRAMES_PER_SECOND / NetMeter.TICKS_PER_SECOND:
		problem = "test is wrong: only %d frames were spoken" % spoken
	elif problem.is_empty() and coop.host.voice.over_budget > 0:
		problem = "the host dropped %d of %d frames from a normal talker" % [coop.host.voice.over_budget, spoken]
	elif problem.is_empty() and passed < spoken:
		problem = "the host passed on %d of %d frames" % [passed, spoken]
	elif problem.is_empty() and heard < passed * (Hosted.PLAYERS - 1):
		problem = "the bots heard %d frames, not %d" % [heard, passed * (Hosted.PLAYERS - 1)]
	coop.stop()
	return problem


func test_bots_ignore_voice_and_keep_flying() -> String:
	# A voice frame on the game channel would read as a bad packet; on channel 1
	# a bot only counts it.
	var coop: HostedCoop = HostedCoop.new()
	var problem: String = coop.start(_rig._header(), Hosted.HostPilot.new(0), _rig._bots())
	if problem.is_empty():
		var frame: PackedByteArray = PackedByteArray([1, 2, 3, 4])
		var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
		var ticks: int = 0
		while ticks < 60 and Time.get_ticks_msec() < deadline:
			if coop.tick():
				ticks += 1
				coop.client.speak(frame)
			else:
				OS.delay_usec(200)
		_drain(coop)
		problem = coop.problems()
		for bot: NetBot in coop.bots:
			if problem.is_empty() and (bot.disconnected or bot.voice_heard == 0):
				problem = "bot %d heard %d frames (disconnected: %s)" % [bot.own_ship, bot.voice_heard, bot.disconnected]
	coop.stop()
	return problem


func test_a_talking_bot_is_heard_by_the_hosting_player_from_its_ship() -> String:
	var coop: HostedCoop = HostedCoop.new()
	var problem: String = coop.start(_rig._header(), Hosted.HostPilot.new(0), _rig._bots())
	var heard: int = 0
	if problem.is_empty():
		var tone: Array[PackedByteArray] = VoiceTone.frames(10)
		coop.bots[0].voice_source = func(frame: int) -> PackedByteArray: return tone[frame % tone.size()]
		var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
		var ticks: int = 0
		var talker: int = coop.bots[0].own_ship
		while ticks < TALK_TICKS and Time.get_ticks_msec() < deadline:
			if coop.tick():
				ticks += 1
				heard += coop.client.voice.inbox.pop(talker).size()
			else:
				OS.delay_usec(200)
		_drain(coop)
		heard += coop.client.voice.inbox.pop(talker).size()
		problem = coop.problems()
		var spoken: int = coop.bots[0].voice_spoken
		print("  bot voice: %d spoken, %d heard by the hosting player" % [spoken, heard])
		if problem.is_empty() and spoken < TALK_TICKS * VoiceMessages.FRAMES_PER_SECOND / NetMeter.TICKS_PER_SECOND - 5:
			problem = "the bot spoke only %d frames in %d ticks" % [spoken, ticks]
		elif problem.is_empty() and heard < spoken:
			problem = "the hosting player heard %d of the bot's %d frames" % [heard, spoken]
		elif problem.is_empty() and coop.bots[1].voice_heard == 0:
			problem = "the other bots were not passed the talker's voice"
	coop.stop()
	return problem


## Lets frames in flight arrive, giving the host the time that passes.
func _drain(coop: HostedCoop) -> void:
	for _round: int in DRAIN_ROUNDS:
		coop.host.poll(1)
		for bot: NetBot in coop.bots:
			bot.poll()
		coop.client.poll()
		OS.delay_usec(500)
