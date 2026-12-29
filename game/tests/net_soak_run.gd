extends SceneTree

## A co-op team goes from level to level of one run at 150 ms and 2% loss (#3022,
## MP-6, MP-8, RUN-1), run by hand:
##
##   godot --headless --path game -s res://tests/net_soak_run.gd
##   godot --headless --path game -s res://tests/net_soak_run.gd -- --link-seed=9 --seeds=1
##
## Each of `--seeds` link seeds from `--link-seed` is flown twice
## (`net_soak_run_flight.gd`): with everyone there, and with a joiner cut off for
## good while level 2 is loading. It prints each flight's link seed, which flies it
## again, and how long the level changes took. It flies them all and exits 0 only if
## none failed. `test_net_soak_run.gd` flies one seed in CI.

const RunFlight := preload("res://tests/net_soak_run_flight.gd")


func _init() -> void:
	var first: int = _number("--link-seed=", 1)
	var seeds: int = _number("--seeds=", 10)
	if first < 0 or seeds < 1:
		printerr("--link-seed needs a whole number from 0, --seeds one from 1")
		quit(1)
		return
	print("Run soak: run seed %d, link seeds %d to %d, %d ms, %.0f%% loss" % [RunFlight.RUN_SEED, first,
		first + seeds - 1, RunFlight.Team.LATENCY_MSEC, RunFlight.Team.LOSS * 100.0])
	var failed: int = 0
	var together: Array[int] = []
	var waited: Array[int] = []
	for link_seed: int in range(first, first + seeds):
		for with_cut: bool in [false, true]:
			var flight: RunFlight = RunFlight.new(link_seed, with_cut)
			var problem: String = flight.fly()
			failed += 0 if problem == "" else 1
			print("  %s: %s" % ["passed" if problem == "" else "FAILED, %s" % problem, flight.summary()])
			for change: int in flight.team.changes.size():
				# The one change in which the host waits for the player who is gone.
				(waited if with_cut and change == 0 else together).append(flight.team.changes[change])
	print("Level changes with everyone told there: %s" % _spread(together))
	print("Level changes that waited for the joiner cut off: %s" % _spread(waited))
	print("Run soak: %d flights, %d failed." % [2 * seeds, failed])
	quit(0 if failed == 0 else 1)


static func _spread(changes: Array[int]) -> String:
	if changes.is_empty():
		return "none"
	changes.sort()
	return "%d, %.2f s in the middle, %.2f s at most" % [changes.size(),
		RunFlight.seconds(changes[changes.size() / 2]), RunFlight.seconds(changes[-1])]


## The whole number after `prefix`, `fallback` without the option, -1 for anything else.
static func _number(prefix: String, fallback: int) -> int:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			var text: String = arg.trim_prefix(prefix)
			return int(text) if text.is_valid_int() else -1
	return fallback
