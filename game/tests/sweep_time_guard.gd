extends RefCounted

## The time guard of the 1,000-seed validator sweeps (#1917, GEN-3, PRF-7, DEV-5).
## A fixed wall-clock limit on the whole sweep failed whenever the shared CI
## runner was slow that minute: the same code took 19.5 s to 34.6 s on 5 Dec,
## every seed passing. So each seed is timed on its own and judged against a
## short, fixed piece of GDScript work (the calibration slice) run on the same
## machine, in the same process, between every `CALIBRATE_EVERY` seeds. A slow
## runner makes both slower and the ratio stays put; a slower validator makes
## only the seeds slower, and the ratio grows.
##
## Use: `start()`, pass `on_seed` to `SeedSweep.run`, then `finish()` for the
## stats, `judge` for a failure message and `line` for the log.

## Seeds between calibration slices: about 20 slices over 1,000 seeds, spread
## over the sweep so a runner that slows halfway is seen by both sides.
const CALIBRATE_EVERY: int = 50
## Loop steps in one calibration slice: about 7.5 ms in the Builder's sandbox,
## near a seed's time, so a slice is long enough to time steadily.
const CALIBRATION_STEPS: int = 30000
## The median seed may take this many calibration slices. Measured at 4.3 to
## 4.6 in the Builder's sandbox both idle (33 s sweeps) and with three busy
## loops on its two cores (69 s sweeps), where a fixed 30 s limit failed both
## (#1917). Twice that leaves room for the spread, as the old limit did.
const MEDIAN_LIMIT: float = 9.0
## The mean seed, which a slow tail of seeds raises while the median holds;
## measured about 5% above the median.
const MEAN_LIMIT: float = 10.0
## PRF-7: level generation and load under 8 seconds, so no single seed's
## generation and checks may take that long on any machine.
const SLOWEST_SEED_LIMIT_MS: int = 8000

var _seed_us: Array[int] = []
var _calibration_us: Array[int] = []
var _last_us: int = 0


## Takes the first calibration slice and starts the first seed's clock.
func start() -> void:
	_seed_us.clear()
	_calibration_us.clear()
	_calibration_us.append(calibrate_us())
	_last_us = Time.get_ticks_usec()


## Given to `SeedSweep.run` as its `on_seed`: ends this seed's time and, every
## `CALIBRATE_EVERY` seeds, takes a slice that no seed's time includes.
func on_seed(_level_seed: int) -> void:
	_seed_us.append(Time.get_ticks_usec() - _last_us)
	if _seed_us.size() % CALIBRATE_EVERY == 0:
		_calibration_us.append(calibrate_us())
	_last_us = Time.get_ticks_usec()


## The last slice, then the stats: "seeds", "median_seed_us", "mean_seed_us",
## "slowest_seed_us", "slowest_seed_index", "calibration_us" (the median slice),
## "slices", "median_ratio" and "mean_ratio" (seed times in slices).
func finish() -> Dictionary:
	_calibration_us.append(calibrate_us())
	return stats(_seed_us, _calibration_us)


## One calibration slice, in microseconds. The work is like the validator's:
## vectors, boxes, typed arrays and a dictionary, so the same interpreter and
## memory costs slow it down the same way.
static func calibrate_us() -> int:
	var started: int = Time.get_ticks_usec()
	var sink: int = calibration_work(CALIBRATION_STEPS)
	var took: int = Time.get_ticks_usec() - started
	# `sink` is never negative; the check keeps the work from being skipped.
	return took if sink >= 0 else -took


## The fixed work of a slice: deterministic, with nothing from the run in it.
static func calibration_work(steps: int) -> int:
	var points: Array[Vector3] = []
	var seen: Dictionary[int, int] = {}
	var inside: int = 0
	for index: int in steps:
		var point: Vector3 = Vector3(index % 17, index % 13, index % 11) * 0.5
		points.append(point)
		var box: AABB = AABB(point - Vector3.ONE, Vector3.ONE * 2.0)
		if box.has_point(points[index / 2]):
			inside += 1
		var key: int = index % 97
		seen[key] = seen.get(key, 0) + 1
	return inside + seen.size()


static func stats(seed_us: Array[int], calibration_us: Array[int]) -> Dictionary:
	var found: Dictionary = {"seeds": seed_us.size(), "slices": calibration_us.size(),
			"median_seed_us": 0, "mean_seed_us": 0, "slowest_seed_us": 0, "slowest_seed_index": -1,
			"calibration_us": _median(calibration_us), "median_ratio": 0.0, "mean_ratio": 0.0}
	if seed_us.is_empty():
		return found
	var total: int = 0
	for index: int in seed_us.size():
		total += seed_us[index]
		if seed_us[index] > found["slowest_seed_us"]:
			found["slowest_seed_us"] = seed_us[index]
			found["slowest_seed_index"] = index
	found["median_seed_us"] = _median(seed_us)
	found["mean_seed_us"] = total / seed_us.size()
	var slice: float = maxf(1.0, float(found["calibration_us"]))
	found["median_ratio"] = found["median_seed_us"] / slice
	found["mean_ratio"] = found["mean_seed_us"] / slice
	return found


## "" when the seeds are within every limit, else what went over.
static func judge(found: Dictionary) -> String:
	if found["seeds"] == 0:
		return "no seed was timed"
	var over: Array[String] = []
	if found["median_ratio"] > MEDIAN_LIMIT:
		over.append("median seed %.2f slices, limit %.2f" % [found["median_ratio"], MEDIAN_LIMIT])
	if found["mean_ratio"] > MEAN_LIMIT:
		over.append("mean seed %.2f slices, limit %.2f" % [found["mean_ratio"], MEAN_LIMIT])
	if found["slowest_seed_us"] > SLOWEST_SEED_LIMIT_MS * 1000:
		over.append("seed %d of the sweep took %d ms, PRF-7 limit %d" % [found["slowest_seed_index"],
				found["slowest_seed_us"] / 1000, SLOWEST_SEED_LIMIT_MS])
	if over.is_empty():
		return ""
	return "validator too slow: %s (%s)" % ["; ".join(over), line(found)]


## One line for a log: "seed time: 1000 seeds, median 32.5 ms, mean 33.2 ms,
## slowest 83.2 ms; calibration slice 7.5 ms over 22 slices; median 4.32
## slices (limit 9.00), mean 4.41 (limit 10.00)".
static func line(found: Dictionary) -> String:
	return ("seed time: %d seeds, median %.1f ms, mean %.1f ms, slowest %.1f ms; "
			+ "calibration slice %.1f ms over %d slices; median %.2f slices (limit %.2f), mean %.2f (limit %.2f)") % [
			found["seeds"], found["median_seed_us"] / 1000.0, found["mean_seed_us"] / 1000.0,
			found["slowest_seed_us"] / 1000.0, found["calibration_us"] / 1000.0, found["slices"],
			found["median_ratio"], MEDIAN_LIMIT, found["mean_ratio"], MEAN_LIMIT]


static func _median(values: Array[int]) -> int:
	if values.is_empty():
		return 0
	var sorted: Array[int] = values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
