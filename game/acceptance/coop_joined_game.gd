class_name CoopJoinedGame
extends HostedCoop

## The scene's end of a co-op game it joined, with the host beside it in the same
## process (#3024, DEV-3, MP-8, MP-10). The scene's own end is the game's plain
## `HostedCoop.join`; the host is another `HostedCoop`, opened as a hosting
## headset opens one, that no scene draws. It flies ship 0, the scene ship 1, and a
## `NetBot` each ship after that. Each local tick runs the host once and then the
## scene's end, so nothing needs a thread or a second device.
##
## With `silent_at_tick` set the host falls silent when the scene has flown to that
## tick: it is not run, as on a frozen headset, for `SILENT_MSEC`. The time is the
## wall's, because the scene's watch on its host (`CoopFlight.ended_early`) reads
## that. Meanwhile `sees_sign` is asked once a tick whether the pilot reads the
## host sign, and `take_picture` is called once with it and once after.

const NEVER: int = -1
const SILENT_MSEC: int = 2000
## The replay's ship the scene flies: the first to join after the host's own.
const OWN_SHIP: int = 1
## Frames seen with the sign before its picture, so one of them was drawn, and
## frames without it before the other, so the ships are flying again.
const SIGN_FRAMES: int = 2
const AFTER_FRAMES: int = 60
const SHOT_SILENT: String = "host_silent"
const SHOT_BACK: String = "host_back"

## The host's side; the scene's `host` stays null, as on any joiner.
var hosting: HostedCoop = null
var silent_at_tick: int = NEVER
## Whether the host sign is shown, as the last frame left it.
var sees_sign: Callable = func() -> bool: return false
## Takes a picture of the last frame, named by its one argument.
var take_picture: Callable = func(_name: String) -> void: pass
## The silence after which the sign is due.
var sign_msec: int = HostSilence.new().sign_msec
## Milliseconds from the host's last tick to the first frame with the sign; NEVER without one.
var sign_after_msec: int = NEVER
## How long the host was silent, once it is back; NEVER before.
var silent_msec: int = NEVER
## Frames the sign was missing after it was due, and frames it stood while the host was heard.
var frames_late: int = 0
var frames_stale: int = 0
## How many ticks the scene flew ahead of the agreed game, before the silence and at the latest tick.
var lead_before: int = 0
var lead_now: int = 0
## Microseconds the host's end has taken in `tick`: another headset's work, which a step
## that times frames takes out of this one's (#3199).
var hosting_usec: int = 0

var _silent: bool = false
var _host_ran_msec: int = 0
var _sign_frames: int = 0
var _back_frames: int = 0
var _over: bool = false


## Opens the host for `replay`'s level and has the scene join it, `own_source`
## flying ship 1. Waits until every ship has its player, as a hosting step does
## (`HostedCoopOpening`), so the first frame flies a tick. Returns "" or why not.
func begin(replay: Replay, own_source: ShipInputSource, looping: bool) -> String:
	if replay.ship_count <= OWN_SHIP:
		return "the replay flies one ship"
	var header: Replay = AcceptanceCoopHost.header_of(replay)
	hosting = HostedCoop.new()
	var problem: String = hosting.open(header, ReplayInputSource.new(replay, looping, 0), "127.0.0.1")
	if problem != "":
		return problem
	problem = join(header, own_source, "127.0.0.1", hosting.port())
	if problem != "" or not _wait(func() -> bool: return client.own_ship >= 0):
		return problem if problem != "" else "the scene was not let in: %s" % join_problem()
	_seat_bots(replay, looping)  # After the scene, so that it flies ship 1.
	if not _wait(func() -> bool: return hosting.host.started):
		return "only %d of %d players joined" % [hosting.host.client_count(), replay.ship_count]
	AcceptancePatientWatch.bear([self, hosting])
	_host_ran_msec = Time.get_ticks_msec()
	return ""


func tick() -> bool:
	if _over:
		return false
	var now: int = Time.get_ticks_msec()
	_watch_sign(now)
	_turn_silence(now)
	if not _silent:
		_host_ran_msec = now
		var begun: int = Time.get_ticks_usec()
		hosting.tick()
		hosting_usec += Time.get_ticks_usec() - begun
	var flown: bool = super.tick()
	lead_now = sim().tick - client.sim.tick
	if silent_msec == NEVER and not _silent:
		lead_before = lead_now
	return flown


func problems() -> String:
	var found: PackedStringArray = PackedStringArray()
	for problem: String in [super.problems(), hosting.problems() if hosting != null else "the game has no host"]:
		if problem != "":
			found.append(problem)
	return "; ".join(found)


func stop() -> void:
	_over = true
	super.stop()
	if hosting != null:
		hosting.stop()


## Polls both ends until `done`; false when that takes too long.
func _wait(done: Callable) -> bool:
	for wait: int in HostedCoopOpening.CONNECT_WAITS:
		if done.call():
			return true
		hosting._poll()
		_poll()
		OS.delay_usec(HostedCoopOpening.WAIT_USEC)
	return done.call()


func _seat_bots(replay: Replay, looping: bool) -> void:
	for ship: int in range(OWN_SHIP + 1, replay.ship_count):
		var bot: NetBot = NetBot.new(ReplayInputSource.new(replay, looping, ship), "bot-%d" % ship)
		bot.connect_to(hosting.port())  # A failure is in the bot's `error`.
		hosting.bots.append(bot)


func _turn_silence(now: int) -> void:
	if _silent and now - _host_ran_msec >= SILENT_MSEC:
		_silent = false
		silent_msec = now - _host_ran_msec
	elif not _silent and silent_msec == NEVER and silent_at_tick != NEVER and sim().tick >= silent_at_tick:
		_silent = true


## What the last frame showed; called before anything moves on.
func _watch_sign(now: int) -> void:
	var seen: bool = sees_sign.call()
	if _silent:
		if seen:
			if sign_after_msec == NEVER:
				sign_after_msec = now - _host_ran_msec
			_sign_frames += 1
			if _sign_frames == SIGN_FRAMES:
				take_picture.call(SHOT_SILENT)
		elif now - _host_ran_msec > sign_msec:
			frames_late += 1
	elif seen:
		frames_stale += 1
	elif silent_msec != NEVER:
		_back_frames += 1
		if _back_frames == AFTER_FRAMES:
			take_picture.call(SHOT_BACK)
