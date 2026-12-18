class_name ShaftPanelMotion
extends RefCounted

## The slow movement of a part of a shaft's object on its card (#2656, RUN-1,
## CMF-3, CMF-8, ARC-4): a part in `res://xr/shaft_panel_shapes.json` may hold
##
##     "move": {"kind": "sway", "seconds": 3..30, "by": [x, y, z]}
##     "move": {"kind": "stream", "seconds": ..., "by": [x, y, z], "phase": 0.12..0.88}
##     "move": {"kind": "turn", "seconds": ...}
##     "move": {"kind": "fill", "seconds": ..., "low": 0.1..1}
##
## `sway` goes `by` metres from the part's place and back, easing at both ends
## (the lift's cage). `stream` runs one way along `by` and starts over, the
## part resting `phase` of the way along; it shrinks away at the end and grows
## back at the start, so it never pops (ore down the chute). `turn` goes round
## the part's own centre, facing the pilot (the vent's fan). `fill` lowers the
## part's top to `low` of its height and back over a fixed bottom (the sump's
## level). One round of each takes `seconds`.
##
## Every movement starts at the part's own place, so a still card is the file's
## picture. Only the place and size of a part change, never its colour, and
## `seconds` has a floor, so nothing can flash (CMF-8). The whole path must
## stay within the look's cube. This reads no preset and no state (ARC-3):
## `ShaftPanelCard.play` is only called where it may move.

## The keys each kind takes besides `kind` and `seconds`.
const KINDS: Dictionary[String, Array] = {"sway": ["by"], "stream": ["by", "phase"], "turn": [], "fill": ["low"]}
## A four-bladed fan at the floor passes a spot 4 times in 3 s, under twice a second.
const SECONDS_LIMITS: Array[float] = [3.0, 30.0]
## The share of a stream's path over which a part grows at the start and shrinks at the end.
const STREAM_EDGE: float = 0.12
const LOW_LIMITS: Array[float] = [0.1, 1.0]
## A basis scaled to nothing cannot be inverted, so a shrunk part keeps this much.
const LEAST_SCALE: float = 0.01


## The movement in `value` for a part of `size` at `place`, whose path must stay
## `half_m` from the look's centre: {"kind", "seconds", "by": Vector3, "phase",
## "low"}, or the problem as a text naming the field.
static func parse(value: Variant, size: Vector3, place: Vector3, half_m: float) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return "move must be an object"
	var move: Dictionary = value
	if typeof(move.get("kind")) != TYPE_STRING or not KINDS.has(move["kind"]):
		return "move.kind must be one of %s" % [KINDS.keys()]
	var kind: String = move["kind"]
	var known: Array = ["kind", "seconds"] + KINDS[kind]
	for key: Variant in move:
		if not known.has(key):
			return "move has an unknown key \"%s\" for a %s" % [str(key), kind]
	if not _within(move.get("seconds"), SECONDS_LIMITS):
		return "move.seconds must be a number within %s..%s" % SECONDS_LIMITS
	var read: Dictionary = {"kind": kind, "seconds": float(move["seconds"]), "by": Vector3.ZERO, "phase": 0.0, "low": 1.0}
	if known.has("by"):
		var by: Array = ShaftPanelShapes._numbers(move.get("by"), 3)
		if by.is_empty():
			return "move.by must be three numbers"
		read["by"] = Vector3(by[0], by[1], by[2])
	if known.has("phase"):
		if not _within(move.get("phase"), [STREAM_EDGE, 1.0 - STREAM_EDGE]):
			return "move.phase must be a number within %s..%s" % [STREAM_EDGE, 1.0 - STREAM_EDGE]
		read["phase"] = float(move["phase"])
	if known.has("low"):
		if not _within(move.get("low"), LOW_LIMITS):
			return "move.low must be a number within %s..%s" % LOW_LIMITS
		read["low"] = float(move["low"])
	if _reach(read, size, place) > half_m:
		return "move reaches past %s m from the look's centre" % half_m
	return read


## Where a part of `size` resting at `rest` is `seconds` into `move`.
static func at(rest: Transform3D, size: Vector3, move: Dictionary, seconds: float) -> Transform3D:
	var round_part: float = seconds / float(move["seconds"])
	# 0 at the part's own place, 1 at the far end, easing at both.
	var swing: float = 0.5 - 0.5 * cos(TAU * round_part)
	match move["kind"]:
		"sway":
			return Transform3D(rest.basis, rest.origin + (move["by"] as Vector3) * swing)
		"stream":
			var along: float = fposmod(float(move["phase"]) + round_part, 1.0)
			var grown: float = clampf(minf(along, 1.0 - along) / STREAM_EDGE, LEAST_SCALE, 1.0)
			return Transform3D(rest.basis * Basis.from_scale(Vector3.ONE * grown),
				rest.origin + (move["by"] as Vector3) * (along - float(move["phase"])))
		"turn":
			return Transform3D(Basis(Vector3.BACK, TAU * fposmod(round_part, 1.0)) * rest.basis, rest.origin)
		"fill":
			var height: float = lerpf(1.0, move["low"], swing)
			return Transform3D(rest.basis * Basis.from_scale(Vector3(1.0, height, 1.0)),
				rest.origin - rest.basis.y * size.y * (1.0 - height) * 0.5)
	return rest


## The file's per-preset switch: `MapEffects.PRESET_KEYS` to bool, or the problem.
static func parse_switches(value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).size() != MapEffects.PRESET_KEYS.size():
		return "\"move_on\" must switch each of %s" % [MapEffects.PRESET_KEYS]
	for preset: String in MapEffects.PRESET_KEYS:
		if typeof(value.get(preset)) != TYPE_BOOL:
			return "\"move_on.%s\" must be true or false" % preset
	return value


## The furthest any axis of the part gets from the look's centre on its path,
## measured as the shapes file measures a still part.
static func _reach(move: Dictionary, size: Vector3, place: Vector3) -> float:
	var by: Vector3 = move["by"]
	var half: Vector3 = size * 0.5
	if move["kind"] == "turn":
		var corner: float = Vector2(half.x, half.y).length()
		half = Vector3(corner, corner, half.z)
	var first: Vector3 = (place - by * float(move["phase"])).abs() + half
	var last: Vector3 = (place + by * (1.0 - float(move["phase"]))).abs() + half
	return maxf(first[first.max_axis_index()], last[last.max_axis_index()])


## A bool must not pass as 0 or 1.
static func _within(value: Variant, limits: Array) -> bool:
	return ShaftPanelShapes._is_number(value) and float(value) >= float(limits[0]) and float(value) <= float(limits[1])
