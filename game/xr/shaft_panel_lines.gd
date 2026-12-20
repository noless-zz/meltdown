class_name ShaftPanelLines
extends RefCounted

## What a shaft changes on the next level against a plain shaft, in words
## (#2566, RUN-1, RUN-6, CRF-7, DEV-7): one line each for robots, the alarm
## and the finds, coloured worse, better or usual. The owner could not tell
## from "robots x1.2, alarm x0.8: rare finds" what was better or worse, or
## what the alarm and the finds meant. Parsed from the `lines` block of
## `res://xr/shaft_panel.json` (ARC-4):
##
##     {"rows": [{"source": "robots"|"alarm"|"finds", "more": "... {percent} ...",
##                "fewer": "... {percent} ...", "usual": "...", "more_is": "worse"|"better"}, ...],
##      "worse_color": [r, g, b], "better_color": [r, g, b], "usual_color": [r, g, b],
##      "key_text": "...", "font_size": 12..64}
##
## The numbers come only from the shaft's own `ShaftOffer` values, the ones the
## run flies with; the data's words hold no digit, so a number cannot be typed
## into a line and drift from the run (#2566 criterion 2). Each source is the
## change the core makes against a level with no shaft:
##
## - `robots`: `risk.robot_count`, which scales the level's robot count
##   (`RunLevelTerms.level_robot_scale`).
## - `alarm`: `risk.alarm`, which multiplies every rise of the alarm in
##   `Alarm.step` (`core/alarm.gd`): the quiet rise, each shot and each robot
##   woken. So the line says how much faster or slower the alarm rises.
## - `finds`: the tier 3 (rare) component chance, which
##   `ComponentPickupRules.chance_of` scales by the tier's weight over the mean
##   weight. A level with no shaft drops unweighted, as equal weights would.
##
## The change is rounded to a whole percent; 0 reads as `usual`.
##
## The words are short so the letters can be large (#2785): a line must reach
## #1359's 0.9 degrees from the seat on an outer card and still fit its card on
## one line, "more rare finds +80%" being the widest a shipped shaft gives.

const KEYS: Array[String] = ["rows", "worse_color", "better_color", "usual_color", "key_text", "font_size"]
const ROW_KEYS: Array[String] = ["source", "more", "fewer", "usual", "more_is"]
const SOURCES: Array[String] = ["robots", "alarm", "finds"]
const TONES: Array[String] = ["worse", "better"]
const MARK: String = "{percent}"
const FONT_RANGE: Array[float] = [12.0, 64.0]
## The rare tier the `finds` line counts, 1-based as `ComponentDef` tiers are.
const RARE_TIER: int = 3

## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"rows": [
		{"source": "robots", "more": "more robots +{percent}%", "fewer": "fewer robots -{percent}%",
			"usual": "usual robots", "more_is": "worse"},
		{"source": "alarm", "more": "faster alarm +{percent}%", "fewer": "slower alarm -{percent}%",
			"usual": "usual alarm", "more_is": "worse"},
		{"source": "finds", "more": "more rare finds +{percent}%", "fewer": "fewer rare finds -{percent}%",
			"usual": "usual rare finds", "more_is": "better"},
	],
	"worse_color": Color(1.0, 0.7, 0.2),
	"better_color": Color(0.35, 1.0, 0.45),
	"usual_color": Color(0.62, 0.64, 0.68),
	"key_text": "Rare finds craft the higher upgrades.",
	"font_size": 37.0,
}


## The lines of a shaft with `risk` ({"robot_count", "alarm"}) and tier
## `weights`, in `lines["rows"]` order: [{"source", "text", "tone":
## "worse"|"better"|"usual", "color": Color, "percent": int}].
static func for_shaft(lines: Dictionary, risk: Dictionary, weights: Array) -> Array[Dictionary]:
	var shown: Array[Dictionary] = []
	for row: Dictionary in lines["rows"]:
		var percent: int = percent_of(row["source"], risk, weights)
		var trend: String = "usual" if percent == 0 else ("more" if percent > 0 else "fewer")
		var tone: String = "usual"
		if trend != "usual":
			var worse: bool = (row["more_is"] == "worse") == (trend == "more")
			tone = "worse" if worse else "better"
		shown.append({"source": row["source"], "text": (row[trend] as String).replace(MARK, str(absi(percent))),
			"tone": tone, "color": lines[tone + "_color"], "percent": percent})
	return shown


## The texts of `for_shaft`'s lines joined one per line, for a single label.
static func text_of(lines: Dictionary, risk: Dictionary, weights: Array) -> String:
	var texts: PackedStringArray = PackedStringArray()
	for line: Dictionary in for_shaft(lines, risk, weights):
		texts.append(line["text"])
	return "\n".join(texts)


## The signed whole-percent change `source` makes against a plain shaft.
static func percent_of(source: String, risk: Dictionary, weights: Array) -> int:
	var factor: float = 1.0
	match source:
		"robots":
			factor = float(risk.get("robot_count", 1.0))
		"alarm":
			factor = float(risk.get("alarm", 1.0))
		"finds":
			factor = rare_factor(weights)
	return roundi((factor - 1.0) * 100.0)


## How many times a plain level's chance the rare tier drops with tier
## `weights`: its weight over the mean, as `ComponentPickupRules.chance_of`
## scales it; 1.0 for no weights.
static func rare_factor(weights: Array) -> float:
	if weights.size() < RARE_TIER:
		return 1.0
	var total: float = 0.0
	for weight: Variant in weights:
		total += float(weight)
	if total <= 0.0:
		return 1.0
	return float(weights[RARE_TIER - 1]) / (total / float(weights.size()))


## The block with colours as `Color` and the size as a float, or a dictionary
## holding only `"error"`, naming the field under `lines`.
static func parse(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return {"error": "\"lines\" must be an object"}
	var data: Dictionary = value
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			return {"error": "unknown key \"lines.%s\"" % str(key)}
	for key: String in KEYS:
		if not data.has(key):
			return {"error": "missing key \"lines.%s\"" % key}
	var parsed: Dictionary = {}
	var rows: Variant = _parse_rows(data["rows"])
	if typeof(rows) == TYPE_STRING:
		return {"error": rows}
	parsed["rows"] = rows
	for tone: String in ["worse", "better", "usual"]:
		var color: Variant = _color(data[tone + "_color"])
		if color == null:
			return {"error": "\"lines.%s_color\" must be [red, green, blue], each within 0..1" % tone}
		parsed[tone + "_color"] = color
	var problem: String = _check_words("lines.key_text", data["key_text"], false)
	if problem != "":
		return {"error": problem}
	parsed["key_text"] = data["key_text"]
	var size: Variant = data["font_size"]
	if (typeof(size) != TYPE_INT and typeof(size) != TYPE_FLOAT) or float(size) < FONT_RANGE[0] \
			or float(size) > FONT_RANGE[1]:
		return {"error": "\"lines.font_size\" must be a number within %s..%s" % [FONT_RANGE[0], FONT_RANGE[1]]}
	parsed["font_size"] = float(size)
	return parsed


## The rows, one per source in any order, or the problem as a String.
static func _parse_rows(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != SOURCES.size():
		return "\"lines.rows\" must be a list of %d rows, one per source %s" % [SOURCES.size(), SOURCES]
	var rows: Array = []
	var seen: Array[String] = []
	for i: int in (value as Array).size():
		var where: String = "lines.rows[%d]" % i
		var row: Variant = value[i]
		if typeof(row) != TYPE_DICTIONARY or (row as Dictionary).size() != ROW_KEYS.size():
			return "\"%s\" must have exactly the keys %s" % [where, ROW_KEYS]
		for key: String in ROW_KEYS:
			if not (row as Dictionary).has(key):
				return "\"%s\" must have exactly the keys %s" % [where, ROW_KEYS]
		var source: Variant = row["source"]
		if typeof(source) != TYPE_STRING or not SOURCES.has(source) or seen.has(source):
			return "\"%s.source\" must be one of %s, each once" % [where, SOURCES]
		seen.append(source)
		if typeof(row["more_is"]) != TYPE_STRING or not TONES.has(row["more_is"]):
			return "\"%s.more_is\" must be one of %s" % [where, TONES]
		for key: String in ["more", "fewer", "usual"]:
			var problem: String = _check_words("%s.%s" % [where, key], row[key], key != "usual")
			if problem != "":
				return problem
		rows.append({"source": source, "more": row["more"], "fewer": row["fewer"], "usual": row["usual"],
			"more_is": row["more_is"]})
	return rows


## Words that are not empty and hold no digit; with `marked`, they must
## hold `MARK`, where the shaft's own number goes, and otherwise must not.
static func _check_words(where: String, value: Variant, marked: bool) -> String:
	if typeof(value) != TYPE_STRING or (value as String).strip_edges() == "":
		return "\"%s\" must be a text that is not empty" % where
	var text: String = value
	for i: int in text.length():
		if text.unicode_at(i) >= 48 and text.unicode_at(i) <= 57:
			return "\"%s\" holds a number; numbers come from the shaft file, never the words" % where
	if marked != text.contains(MARK):
		return "\"%s\" must %s %s" % [where, "contain" if marked else "not contain", MARK]
	return ""


static func _color(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return null
	for part: Variant in value:
		if (typeof(part) != TYPE_INT and typeof(part) != TYPE_FLOAT) or float(part) < 0.0 or float(part) > 1.0:
			return null
	return Color(float(value[0]), float(value[1]), float(value[2]))
