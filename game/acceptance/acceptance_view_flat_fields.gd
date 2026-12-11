class_name AcceptanceViewFlatFields
extends RefCounted

## The data-file side of `AcceptanceViewFlatCheck` (#2115): its constants,
## thresholds and sampling state, the reader of `view_flat.json`, and the
## static image measures. A base class of its own so the check, which grows
## with every #734 follow-up, stays under the 300-line limit in `CLAUDE.md`;
## everything here is still reached through `AcceptanceViewFlatCheck`.

const DATA_PATH: String = "res://acceptance/view_flat.json"
## The suite key a view_not_flat step must list, and no other step may.
const KEY_SECONDS: String = "view_seconds"
const STEP_KEYS: Array[String] = [KEY_SECONDS]
## Longer than this is a mistyped suite, not a check.
const MAX_SECONDS: float = 600.0
## The issue asks for a sample at least every 2 s: the collapse lasted a moment.
const MAX_INTERVAL_SECONDS: float = 2.0
const DATA_KEYS: Array[String] = ["sample_interval_seconds", "sample_size", "colour_levels",
	"flat_luminance_stddev_below", "flat_colours_below"]

## The data file's values; `error` says why they could not be read, or "".
var interval_seconds: float = MAX_INTERVAL_SECONDS
var sample_size: int = 64
var colour_levels: int = 16
var flat_stddev_below: float = 0.0
var flat_colours_below: int = 0
var error: String = ""
## How long the step samples.
var seconds: float = 0.0
## Returns the eye Image, or a String saying why there is none.
var grab: Callable = Callable()
## One entry per sample judged: `time`, `stddev`, `colours`, `flat`.
var samples: Array[Dictionary] = []
## Samples whose image could not be read, and the first reason.
var unread: int = 0
var unread_reason: String = ""
## Of those, the ones whose source gave no picture to sample (#1847).
var no_picture: int = 0
## "read from <source>" for the last picture judged, said in the message (#1935).
var read_from: String = ""
## The frame's draw calls, or -1 where they are not read; tests pass their own.
var draw_calls: Callable = AcceptanceEyeImage.frame_draw_calls

var _seen_seconds: float = 0.0
var _next_sample: float = 0.0


## `stddev` (luminance, 0 to 1) and `colours` (distinct after quantising each
## channel to `levels` steps) of `image` scaled to `size` square. Works on a copy.
static func measure(image: Image, size: int, levels: int) -> Dictionary:
	var copy: Image = image.duplicate() as Image
	if copy.is_compressed():
		copy.decompress()
	copy.convert(Image.FORMAT_RGB8)
	if copy.get_width() != size or copy.get_height() != size:
		copy.resize(size, size, Image.INTERPOLATE_BILINEAR)
	var total: float = 0.0
	var total_squares: float = 0.0
	var seen: Dictionary = {}
	for y: int in size:
		for x: int in size:
			var colour: Color = copy.get_pixel(x, y)
			var luminance: float = 0.2126 * colour.r + 0.7152 * colour.g + 0.0722 * colour.b
			total += luminance
			total_squares += luminance * luminance
			seen[_quantised(colour.r, levels) * levels * levels + _quantised(colour.g, levels) * levels
				+ _quantised(colour.b, levels)] = true
	var count: float = float(size * size)
	var mean: float = total / count
	var variance: float = maxf(total_squares / count - mean * mean, 0.0)
	return {"stddev": snappedf(sqrt(variance), 0.0001), "colours": seen.size()}


static func _quantised(channel: float, levels: int) -> int:
	return clampi(int(channel * levels), 0, levels - 1)


## The range of the samples' luminance stddev and colour counts, so a step
## message shows how far the view was from the limits, pass or fail (#1439).
static func spread_of(taken: Array[Dictionary]) -> Dictionary:
	var stddevs: Array[float] = []
	var colours: Array[int] = []
	for entry: Dictionary in taken:
		stddevs.append(float(entry["stddev"]))
		colours.append(int(entry["colours"]))
	stddevs.sort()
	colours.sort()
	return {"lowest_luminance_stddev": stddevs[0], "highest_luminance_stddev": stddevs[-1],
		"median_luminance_stddev": stddevs[stddevs.size() / 2], "fewest_colours": colours[0],
		"most_colours": colours[-1]}


## Reads and checks the data file. Returns the problem, or "".
func _load(path: String) -> String:
	var text: String = FileAccess.get_file_as_string(path)
	if text == "":
		return "%s: cannot read (%s)" % [path, error_string(FileAccess.get_open_error())]
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return "%s: not a JSON object" % path
	var data: Dictionary = parsed
	for key: String in data.keys():
		if not DATA_KEYS.has(key):
			return "%s.%s: unknown key" % [path, key]
	for key: String in DATA_KEYS:
		if not data.has(key):
			return "%s.%s: missing" % [path, key]
		# A bool must not pass as 0 or 1.
		if (typeof(data[key]) != TYPE_FLOAT and typeof(data[key]) != TYPE_INT) or not is_finite(float(data[key])):
			return "%s.%s: must be a number" % [path, key]
	interval_seconds = float(data["sample_interval_seconds"])
	flat_stddev_below = float(data["flat_luminance_stddev_below"])
	if not interval_seconds > 0.0 or interval_seconds > MAX_INTERVAL_SECONDS:
		return "%s.sample_interval_seconds: must be above 0 and at most %s" % [path, MAX_INTERVAL_SECONDS]
	if not flat_stddev_below > 0.0 or flat_stddev_below > 0.5:
		return "%s.flat_luminance_stddev_below: must be above 0 and at most 0.5" % path
	for key: String in ["sample_size", "colour_levels", "flat_colours_below"]:
		if float(data[key]) != floorf(float(data[key])) or float(data[key]) < 2.0 or float(data[key]) > 256.0:
			return "%s.%s: must be a whole number from 2 to 256" % [path, key]
	sample_size = int(data["sample_size"])
	colour_levels = int(data["colour_levels"])
	flat_colours_below = int(data["flat_colours_below"])
	return ""
