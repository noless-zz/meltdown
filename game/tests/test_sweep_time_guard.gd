extends RefCounted

## The seed sweeps' time guard (#1917, GEN-3, PRF-7, DEV-5): it passes an
## ordinary sweep, fails one whose validator is made artificially slow, and
## judges seed times in calibration slices, so a uniformly slower machine
## changes nothing while a slower validator fails.

const SeedSweep := preload("res://tests/seed_sweep.gd")
const SweepTimeGuard := preload("res://tests/sweep_time_guard.gd")
## Enough seeds for a steady median, few enough for a quick test.
const SEEDS: int = 40
## A shared range, so these levels are usually generated already (#956).
const FIRST_SEED: int = 1


## Seed times (µs) of `count` seeds at `seed_us`, judged against slices of `slice_us`.
func _stats(seed_us: int, slice_us: int, count: int = 100) -> Dictionary:
	var seeds: Array[int] = []
	seeds.resize(count)
	seeds.fill(seed_us)
	return SweepTimeGuard.stats(seeds, [slice_us, slice_us, slice_us] as Array[int])


## The real sweep over `SEEDS` seeds with `delay_us` slept inside every seed.
func _timed_sweep(delay_us: int) -> Array[Dictionary]:
	var guard: SweepTimeGuard = SweepTimeGuard.new()
	var slowed: Callable = func(level_seed: int) -> void:
		# The stand-in for a slow check: it runs before the seed's clock stops.
		if delay_us > 0:
			OS.delay_usec(delay_us)
		guard.on_seed(level_seed)
	guard.start()
	var result: Dictionary = SeedSweep.run(FIRST_SEED, SEEDS, SeedSweep.MODULE_COUNT,
			SeedSweep.KEPT_FAILURES, {}, 1, slowed)
	var timed: Array[Dictionary] = [result, guard.finish()]
	return timed


func test_an_ordinary_sweep_passes_the_guard() -> String:
	var timed: Array[Dictionary] = _timed_sweep(0)
	if timed[0]["failed"] != 0:
		return "seeds failed: %s" % [timed[0]["failures"]]
	if timed[1]["seeds"] != SEEDS:
		return "%d seeds timed of %d" % [timed[1]["seeds"], SEEDS]
	var late: String = SweepTimeGuard.judge(timed[1])
	return "" if late == "" else late


func test_a_sweep_with_an_artificially_slow_check_fails_the_guard() -> String:
	# Twice the median limit in slices, slept in every seed: over the limit on
	# any machine, since sleep never takes less than asked.
	var slice_us: int = SweepTimeGuard.calibrate_us()
	var delay: int = int(slice_us * SweepTimeGuard.MEDIAN_LIMIT * 2.0)
	var timed: Array[Dictionary] = _timed_sweep(delay)
	if timed[0]["failed"] != 0:
		return "seeds failed: %s" % [timed[0]["failures"]]
	var late: String = SweepTimeGuard.judge(timed[1])
	if not late.contains("median seed"):
		return "a seed slowed by %d µs passed: %s" % [delay, SweepTimeGuard.line(timed[1])]
	return "" if late.contains("seed time:") else "the failure does not print the timings: %s" % late


func test_a_uniformly_slower_machine_does_not_change_the_verdict() -> String:
	for factor: int in [1, 2, 3]:
		var found: Dictionary = _stats(20000 * factor, 10000 * factor)
		if not is_equal_approx(found["median_ratio"], 2.0):
			return "factor %d: median ratio %s" % [factor, found["median_ratio"]]
		if SweepTimeGuard.judge(found) != "":
			return "factor %d failed: %s" % [factor, SweepTimeGuard.judge(found)]
	return ""


func test_a_slower_validator_on_the_same_machine_fails() -> String:
	var found: Dictionary = _stats(10000 * int(SweepTimeGuard.MEDIAN_LIMIT + 1.0), 10000)
	var late: String = SweepTimeGuard.judge(found)
	return "" if late.contains("median seed") else "passed: %s" % SweepTimeGuard.line(found)


func test_a_slow_tail_fails_on_the_mean_while_the_median_holds() -> String:
	var seeds: Array[int] = []
	for index: int in 100:
		# A fifth of the seeds a hundred times slower: the median stays at 1 slice.
		seeds.append(1000000 if index % 5 == 0 else 10000)
	var found: Dictionary = SweepTimeGuard.stats(seeds, [10000] as Array[int])
	var late: String = SweepTimeGuard.judge(found)
	if late.contains("median seed"):
		return "the median moved: %s" % late
	return "" if late.contains("mean seed") else "passed: %s" % SweepTimeGuard.line(found)


func test_one_seed_over_prf_7_fails_naming_it() -> String:
	var seeds: Array[int] = [10000, 10000, (SweepTimeGuard.SLOWEST_SEED_LIMIT_MS + 1) * 1000, 10000]
	var found: Dictionary = SweepTimeGuard.stats(seeds, [10000000] as Array[int])
	var late: String = SweepTimeGuard.judge(found)
	return "" if late.contains("seed 2 of the sweep took 8001 ms") else "got \"%s\"" % late


func test_no_timed_seed_fails() -> String:
	var found: Dictionary = SweepTimeGuard.stats([] as Array[int], [1000] as Array[int])
	return "" if SweepTimeGuard.judge(found) == "no seed was timed" else "an empty sweep passed"


func test_calibration_slices_are_spread_over_the_sweep() -> String:
	var guard: SweepTimeGuard = SweepTimeGuard.new()
	guard.start()
	for level_seed: int in SweepTimeGuard.CALIBRATE_EVERY * 2:
		guard.on_seed(level_seed)
	var found: Dictionary = guard.finish()
	# One before, one after each `CALIBRATE_EVERY` seeds, one at the end.
	return "" if found["slices"] == 4 else "%d slices" % found["slices"]


func test_the_calibration_work_is_fixed() -> String:
	var first: int = SweepTimeGuard.calibration_work(SweepTimeGuard.CALIBRATION_STEPS)
	var again: int = SweepTimeGuard.calibration_work(SweepTimeGuard.CALIBRATION_STEPS)
	return "" if first == again and first > 0 else "work gave %d then %d" % [first, again]


func test_the_timing_line_reads_seeds_slices_and_limits() -> String:
	var line: String = SweepTimeGuard.line(_stats(21000, 10000, 1000))
	var expected: String = ("seed time: 1000 seeds, median 21.0 ms, mean 21.0 ms, slowest 21.0 ms; "
			+ "calibration slice 10.0 ms over 3 slices; median 2.10 slices (limit %.2f), mean 2.10 (limit %.2f)") % [
			SweepTimeGuard.MEDIAN_LIMIT, SweepTimeGuard.MEAN_LIMIT]
	return "" if line == expected else "got \"%s\"" % line
