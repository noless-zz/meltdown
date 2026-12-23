class_name CoopHostFrames
extends RefCounted

## The frame work of the m5 `coop_host` and `coop_soak` checks (#2311, PRF-9,
## G5): it hosts a `CoopBotHost` session while the scene keeps drawing, lets it
## settle, then for `measure_seconds` records the time between drawn frames,
## the ticks the host stepped and the clients' traffic. Every frame waits for
## the next drawn one (`AcceptanceFrameHook`), so on the headset each sample is
## one frame the compositor got.
##
## Where nothing is drawn (headless CI) the hook calls back every runner frame
## with the wall clock, so the session still runs and the network part is
## judged; the frame times are then not the headset's and the judge skips them.
##
## With `parts` (the `coop_host` step, #2703) each measured frame is also split
## into what ran in it.

## Seconds of the session before measuring: connecting and the first ticks.
var settle_seconds: float = 0.0
var measure_seconds: float = 0.0
var session: CoopBotHost
## Seconds between drawn frames while measuring.
var frames: Array[float] = []
## True once a frame was really drawn here.
var drawn: bool = false
var done: bool = false
var error: String = ""
## Splits the measured frames, or null for a session that is not split.
var parts: CoopHostParts = null
## Host ticks stepped while measuring, and the seconds that took.
var measured_ticks: int = 0
var measured_seconds: float = 0.0
## Upstream bytes while measuring, one flush per tick as MP-7 is measured (#2287).
var host_bytes: int = 0
var client_bytes: Array[int] = []

var _hook: AcceptanceFrameHook
var _start_usec: int = -1
var _last_usec: int = -1
var _measure_from_usec: int = -1
var _tick_at_measure: int = 0


static func start(hook: AcceptanceFrameHook, p_session: CoopBotHost, p_settle: float, p_measure: float) -> CoopHostFrames:
	var work: CoopHostFrames = CoopHostFrames.new()
	work.session = p_session
	work.settle_seconds = p_settle
	work.measure_seconds = p_measure
	work._hook = hook
	hook.on_end(work._end)
	work.error = p_session.start()
	if work.error == "":
		hook.next_drawn_frame(work._frame)
	return work


## `start` for `game`, with the frames split into parts; `main` is the scene.
static func start_split(hook: AcceptanceFrameHook, game: CoopHostGame, main: Node, p_settle: float,
		p_measure: float) -> CoopHostFrames:
	var work: CoopHostFrames = start(hook, game, p_settle, p_measure)
	if work.error == "":
		work.parts = CoopHostParts.new(game.hosted, hook.draws)
		work.parts.begin(main)
	return work


func _frame(was_drawn: bool, at_usec: int) -> void:
	drawn = drawn or was_drawn
	if _start_usec < 0:
		_start_usec = at_usec
	var since: float = (at_usec - _start_usec) / 1000000.0
	if parts != null and _measure_from_usec >= 0:
		parts.add_frame((at_usec - _last_usec) / 1000000.0)
	var begun: int = Time.get_ticks_usec()
	session.frame((at_usec - _start_usec) / 1000)
	ViewPartTimes.skip(Time.get_ticks_usec() - begun)  # The session is no view work.
	if session.error != "":
		error = session.error
		_end()
		return
	if _measure_from_usec < 0 and since >= settle_seconds and session.connected():
		_measure_from_usec = at_usec
		_tick_at_measure = session.host.sim.tick
		for client: NetClient in session.clients:
			client.meter.reset()
		session.host.meter.reset()
	elif _measure_from_usec >= 0:
		frames.append((at_usec - _last_usec) / 1000000.0)
		measured_seconds = (at_usec - _measure_from_usec) / 1000000.0
		measured_ticks = session.host.sim.tick - _tick_at_measure
	_last_usec = at_usec
	if _measure_from_usec >= 0 and measured_seconds >= measure_seconds:
		host_bytes = session.host.meter.per_tick_bytes(measured_ticks)
		for client: NetClient in session.clients:
			client_bytes.append(client.meter.per_tick_bytes(measured_ticks))
		done = true
		_end()
		return
	_hook.next_drawn_frame(_frame)


func _end() -> void:
	if parts != null:
		parts.end()
	if session != null:
		session.stop()
