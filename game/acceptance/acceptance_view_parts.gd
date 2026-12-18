class_name AcceptanceViewParts
extends RefCounted

## A frame_budget step's view update split into the view systems it runs
## (#2583, PRF-1, PRF-2): the headset's view update was 10.23 ms of a stress
## frame, and "view update" alone could not say which system to cut. The
## systems mark their own work through `ViewPartTimes`; what no system marked
## (the marks' own cost and what the engine does between two scripts) is
## reported as the rest, so the parts and the rest add up to the view update.
## The engine's work before the first script and after the last has parts of its
## own (`AcceptanceFrameEdges`, #2654). Reported on every platform, never judged (decision record
## 0005): the headset says which part costs most there.

const REST: String = "rest"
## The acceptance run's own work. It is in the view update, so it is reported,
## but no player pays for it: it is never named as the part to cut (#2654).
const MEASURING: String = "acceptance"
const LABEL: String = "view update parts"

## Milliseconds per measured frame by part; every part has one value per frame.
var samples: Dictionary[String, Array] = {}
## The view update of each measured frame, in ms.
var totals: Array[float] = []


## Records one frame: `view_ms` is the frame's view update and `usec_by_part`
## what `ViewPartTimes.take` gave for it. A frame whose view update was not
## read is left out, so the parts are always split from a real total.
func add(view_ms: float, usec_by_part: Dictionary) -> void:
	if not AcceptanceCpuGpuTimes.reported(view_ms):
		return
	var marked: float = 0.0
	for part: Variant in usec_by_part:
		var ms: float = float(usec_by_part[part]) / 1000.0
		_part(String(part)).append(ms)
		marked += ms
	# A part is timed inside the view update, so only rounding takes the rest below 0.
	_part(REST).append(maxf(view_ms - marked, 0.0))
	for name: String in samples:
		if (samples[name] as Array).size() == totals.size():  # Not marked this frame.
			(samples[name] as Array).append(0.0)
	totals.append(view_ms)


## The frames of `name` so far, a part first seen now counting 0 on earlier frames.
func _part(name: String) -> Array:
	if not samples.has(name):
		var earlier: Array[float] = []
		earlier.resize(totals.size())
		earlier.fill(0.0)
		samples[name] = earlier
	return samples[name]


## The parts, costliest mean first, the rest last.
func ranked() -> Array[String]:
	var names: Array[String] = []
	for name: String in samples:
		if name != REST:
			names.append(name)
	names.sort_custom(func(a: String, b: String) -> bool: return mean_ms(a) > mean_ms(b))
	if samples.has(REST):
		names.append(REST)
	return names


func mean_ms(part: String) -> float:
	var values: Array[float] = []
	values.assign(samples.get(part, []))
	return AcceptanceCpuParts.mean_of(values)


func p95_ms(part: String) -> float:
	var values: Array[float] = []
	values.assign(samples.get(part, []))
	return AcceptanceCpuParts.percentile(values, 0.95)


## The costliest part by mean, the rest and the measuring not counted; "" with no parts.
func costliest() -> String:
	for name: String in ranked():
		if name != REST and name != MEASURING:
			return name
	return ""


## Adds each part's mean and p95, the parts' summed mean and the costliest
## part to `measurements` and returns the one-line summary.
func report(measurements: Dictionary) -> String:
	if totals.is_empty():
		measurements["view_parts_summary"] = "%s: no frames split" % LABEL
		return measurements["view_parts_summary"]
	var shown: PackedStringArray = PackedStringArray()
	var summed: float = 0.0
	for part: String in ranked():
		var mean: float = mean_ms(part)
		summed += mean
		measurements["cpu_view_part_%s_mean_ms" % part] = snappedf(mean, 0.001)
		measurements["cpu_view_part_%s_p95_ms" % part] = snappedf(p95_ms(part), 0.001)
		shown.append("%s %.2f/%.2f" % [part, mean, p95_ms(part)])
	var total: float = AcceptanceCpuParts.mean_of(totals)
	measurements["view_parts_frames"] = totals.size()
	measurements["view_parts_sum_mean_ms"] = snappedf(summed, 0.001)
	measurements["view_update_split_mean_ms"] = snappedf(total, 0.001)
	measurements["view_update_costliest"] = costliest()
	var summary: String = "%s, mean/p95 ms over %d frames (view update %.2f): %s; costliest %s" % [
		LABEL, totals.size(), total, ", ".join(shown), costliest()]
	measurements["view_parts_summary"] = summary
	return summary
