extends SceneTree

## The 30-minute network soak of gate G5 (#2286), run by hand, not in CI:
##
##   godot --headless --path game -s res://tests/net_soak_30min.gd
##   godot --headless --path game -s res://tests/net_soak_30min.gd -- --minutes=5 --link-seed=9
##   godot --headless --path game -s res://tests/net_soak_30min.gd -- --minutes=10 --level-seed=20
##   godot --headless --path game -s res://tests/net_soak_30min.gd -- --lost-ship --level-seed=20 --levels=5
##
## Four clients and a host fly 30 minutes of play (108,000 ticks) through links
## with 150 ms one-way latency and 2% loss, every client checking the host's
## hash each second. It prints progress each simulated minute and a summary,
## and exits 0 only with no desync and no error. The same seeds give the same
## session, so a failure replays with the seeds it prints.
##
## With `--level-seed=<n>` it flies generated levels instead of open space
## (#2935), with prediction on: seed n to its end, then n + 1 in a new session,
## and so on until the minutes are flown, since a level is over in one or two.
## It prints what happened in each level, and a soak in which no level reached
## its meltdown fails. It ends with the largest correction of an own ship and the
## traffic against MP-7 (#3105).
##
## With `--lost-ship` it flies the lost-ship story (`net_soak_lost_flight.gd`,
## #2962) on each of `--levels` seeds instead, with the reactor alive and then
## with it destroyed. It flies them all and fails if any of them did.

const NetSoak := preload("res://tests/net_soak.gd")
const NetSoakLevel := preload("res://tests/net_soak_level.gd")
const LostFlight := preload("res://tests/net_soak_lost_flight.gd")
const SIM_SEED: int = 2286
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
const TICKS_PER_MINUTE: int = 3600
## Frames allowed per simulated minute: lockstep at this latency runs at a
## few ticks a second of link time, so this is several times what it needs.
const FRAMES_PER_MINUTE: int = 60000
## The longest one level is flown, 5 minutes: now and then the bots get stuck.
const MOST_LEVEL_TICKS: int = 18000

## The largest of every level flown: an own ship's correction in metres, and what
## one client and the host send in kbps.
var _corrected_m: float = 0.0
var _client_kbps: float = 0.0
var _host_kbps: float = 0.0


func _init() -> void:
	var minutes: int = int(_arg("--minutes=", "30"))
	var link_seed: int = int(_arg("--link-seed=", "7"))
	var level_seed: String = _arg("--level-seed=", "")
	if OS.get_cmdline_user_args().has("--lost-ship"):
		quit(_fly_lost_ships(int(level_seed), int(_arg("--levels=", "5")), link_seed))
		return
	if not level_seed.is_empty():
		_finish(_fly_levels(int(level_seed), minutes, link_seed), minutes)
		return
	print("Soak: %d minutes of play, sim seed %d, link seed %d, %d ms, %.0f%% loss" % [
			minutes, SIM_SEED, link_seed, LATENCY_MSEC, LOSS * 100.0])
	var soak: NetSoak = NetSoak.new(SIM_SEED, link_seed, LATENCY_MSEC, LOSS)
	var problem: String = soak.start(FRAMES_PER_MINUTE)
	var started_msec: int = Time.get_ticks_msec()
	for minute: int in range(1, minutes + 1):
		if not problem.is_empty():
			break
		var target: int = minute * TICKS_PER_MINUTE
		if not soak.run_until(func() -> bool: return _slowest(soak) >= target, FRAMES_PER_MINUTE):
			problem = soak.error if not soak.error.is_empty() else "minute %d did not finish" % minute
		if problem.is_empty():
			problem = soak.check()
		print("  minute %d: %s (%d s wall)" % [minute, soak.summary(),
				(Time.get_ticks_msec() - started_msec) / 1000])
	soak.stop()
	_finish(problem, minutes)


func _finish(problem: String, minutes: int) -> void:
	if problem.is_empty():
		print("Soak passed: no desync in %d minutes." % minutes)
		quit(0)
	else:
		printerr("Soak FAILED: %s" % problem)
		quit(1)


## Flies level after level from `first_seed` for `minutes` of play. Returns ""
## or the first problem.
func _fly_levels(first_seed: int, minutes: int, link_seed: int) -> String:
	print("Soak: %d minutes of play on levels from seed %d, link seed %d, %d ms, %.0f%% loss, predicted" % [
			minutes, first_seed, link_seed, LATENCY_MSEC, LOSS * 100.0])
	var started_msec: int = Time.get_ticks_msec()
	var left: int = minutes * TICKS_PER_MINUTE
	var level_seed: int = first_seed
	var melted: int = 0
	while left > 0:
		var soak: NetSoak = NetSoak.new(level_seed, link_seed, LATENCY_MSEC, LOSS, true, 0, true)
		var level: NetSoakLevel = NetSoakLevel.new(level_seed, soak.players)
		soak.level = level
		var problem: String = soak.start(FRAMES_PER_MINUTE)
		var most: int = mini(left, MOST_LEVEL_TICKS)
		if problem.is_empty() and not soak.run_until(func() -> bool:
				return _slowest(soak) >= most or level.ended(), FRAMES_PER_MINUTE):
			problem = soak.error if not soak.error.is_empty() else "the level did not finish"
		if problem.is_empty():
			problem = soak.check()
			print("  %s; %s; %s (%d s wall)" % [level.summary(), soak.summary(), _measured(soak),
					(Time.get_ticks_msec() - started_msec) / 1000])
		soak.stop()
		if not problem.is_empty():
			return "level seed %d: %s" % [level_seed, problem]
		melted += 1 if level.missing().is_empty() else 0
		left -= level.last_tick
		level_seed += 1
	print("  %d levels flown, %d with a drop, a robot hit and a meltdown" % [level_seed - first_seed, melted])
	print("  largest correction %.2f m; at most %.1f kbps sent by a client (MP-7: 128), %.1f by the host (512)" % [
			_corrected_m, _client_kbps, _host_kbps])
	return "" if melted > 0 else "no level reached its meltdown"


## What `soak`'s level cost, kept if it is the most so far. The host of a soak
## sends to all four players, a hosting headset only to the other three.
func _measured(soak: NetSoak) -> String:
	var corrected: float = 0.0
	var sent: float = 0.0
	for client: NetClient in soak.clients:
		corrected = maxf(corrected, client.prediction.largest_correction_m)
		sent = maxf(sent, NetMeter.kbps(client.meter.per_tick_bytes(client.sim.tick), client.sim.tick))
	var hosted: float = NetMeter.kbps(soak.host.meter.per_tick_bytes(soak.host.sim.tick), soak.host.sim.tick)
	_corrected_m = maxf(_corrected_m, corrected)
	_client_kbps = maxf(_client_kbps, sent)
	_host_kbps = maxf(_host_kbps, hosted)
	return "corrected by %.2f m, clients %.1f kbps, host %.1f kbps" % [corrected, sent, hosted]


## Tells the lost-ship story twice on each level. Returns the exit code.
func _fly_lost_ships(first_seed: int, levels: int, link_seed: int) -> int:
	var failed: int = 0
	for level_seed: int in range(first_seed, first_seed + levels):
		for after_reactor: bool in [false, true]:
			var flight: LostFlight = LostFlight.new(level_seed, after_reactor, link_seed)
			var problem: String = flight.fly()
			failed += 0 if problem.is_empty() else 1
			print("  %s: %s" % ["passed" if problem.is_empty() else "FAILED, %s" % problem, flight.summary()])
	print("Lost ships: %d flights on seeds %d to %d, link seed %d, %d failed." % [
			2 * levels, first_seed, first_seed + levels - 1, link_seed, failed])
	return 0 if failed == 0 else 1


func _arg(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


func _slowest(soak: NetSoak) -> int:
	var tick: int = soak.host.sim.tick
	for client: NetClient in soak.clients:
		tick = mini(tick, client.sim.tick)
	return tick
