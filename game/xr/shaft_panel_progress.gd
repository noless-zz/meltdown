class_name ShaftPanelProgress
extends Node3D

## Where the pilot is in the run, between flights (#2371, RUN-1, CRW-2): a row
## of marks, one per level of the run, the levels already flown filled, the
## next one larger and lit, the ones after it dim, and under it a short line
## such as "LEVEL 2 OF 3   DEPTH 2". The picture comes first and the words are
## small (the owner's note on #1539).
##
## The shaft panel and the dig scene each hold one, placed and worded by a
## `progress` block in their own data file (ARC-4). It shows the numbers it is
## handed and reads nothing else; `place_of` reads them from a run's state
## without changing it (ARC-3, MP-2). Nothing in it moves (CMF-3, CMF-8). It is
## drawn like the panel: unshaded, without the depth test, over the fade.

const DONE: String = "done"
const NEXT: String = "next"
const AHEAD: String = "ahead"
const COLOR_KEYS: Array[String] = ["done_color", "next_color", "ahead_color", "rail_color", "text_color"]
const RANGES: Dictionary[String, Array] = {
	"pip_size_m": [0.005, 0.5],
	"pip_step_m": [0.01, 1.0],
	"row_width_m": [0.05, 4.0],
	"next_scale": [1.0, 3.0],
	"text_drop_m": [0.0, 1.0],
	"font_size": [8.0, 256.0],
	"pixel_size": [0.0001, 0.01],
}
## Must stay this far in front of the eye: farther than the near plane.
const NEAREST_M: float = 0.5
## Without the depth test the order comes from `sorting_offset`: the marks and
## words after the rail behind them, whichever is nearer the eye.
const MARK_OFFSET: float = 0.5

var look: Dictionary = {}

var _rail: MeshInstance3D = null
var _pips: Array[MeshInstance3D] = []
var _kinds: PackedStringArray = PackedStringArray()
var _words: Label3D = null


## `p_look` as `parse` gives it.
func _init(p_look: Dictionary) -> void:
	name = "RunProgress"
	look = p_look
	_rail = _box("Rail", look["rail_color"])
	_rail.sorting_offset = 0.0
	_rail.position = look["position_m"] + Vector3(0.0, 0.0, -0.01)
	_words = Label3D.new()
	_words.name = "Words"
	_words.font_size = roundi(float(look["font_size"]))
	_words.pixel_size = float(look["pixel_size"])
	_words.outline_size = 0
	_words.shaded = false
	_words.double_sided = false
	_words.no_depth_test = true
	_words.render_priority = DestroyedScreen.RENDER_PRIORITY
	_words.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_words.modulate = look["text_color"]
	_words.position = look["position_m"] + Vector3(0.0, -float(look["text_drop_m"]), 0.0)
	_words.sorting_offset = MARK_OFFSET
	add_child(_words)
	visible = false


## The progress block `value` with colours as `Color`, the place as `Vector3`
## and numbers as floats, or a dictionary holding only `"error"`.
static func parse(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {"error": "\"progress\" must be an object"}
	var data: Dictionary = value
	var parsed: Dictionary = {}
	if not data.get("text") is String or not str(data["text"]).contains("{level}") \
			or not str(data["text"]).contains("{count}"):
		return {"error": "progress.text must hold {level} and {count}"}
	parsed["text"] = data["text"]
	for key: String in RANGES:
		var number: Variant = data.get(key)
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:
			return {"error": "progress.%s must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(number) < float(bounds[0]) or float(number) > float(bounds[1]):
			return {"error": "progress.%s is %s, must be within %s..%s" % [key, number, bounds[0], bounds[1]]}
		parsed[key] = float(number)
	for key: String in COLOR_KEYS:
		var parts: Array = _numbers(data.get(key))
		if parts.is_empty() or parts.min() < 0.0 or parts.max() > 1.0:
			return {"error": "progress.%s must be [red, green, blue], each within 0..1" % key}
		parsed[key] = Color(parts[0], parts[1], parts[2])
	var at: Array = _numbers(data.get("position_m"))
	if at.is_empty() or -float(at[2]) < NEAREST_M:
		return {"error": "progress.position_m must be [x, y, z] at least %s m in front" % NEAREST_M}
	parsed["position_m"] = Vector3(at[0], at[1], at[2])
	return parsed


## The level that comes next (1-based), the run's level count and the next
## level's depth, as `Vector3i(level, count, depth)`, read from `state` without
## changing it. Called after an escape has moved the run on, so the current
## level is the next one. Zero for no run.
static func place_of(state: RunState) -> Vector3i:
	if state == null or state.plan == null or state.plan.level_count() == 0:
		return Vector3i.ZERO
	return Vector3i(state.level_index + 1, state.plan.level_count(), state.current_depth())


## The words for `place` with `look`'s text.
static func words_for(p_look: Dictionary, place: Vector3i) -> String:
	return str(p_look["text"]).replace("{level}", str(place.x)).replace("{count}", str(place.y)) \
		.replace("{depth}", str(place.z))


## Shows `place` (`place_of`); a level or count of zero hides it.
func show_place(place: Vector3i) -> void:
	visible = place.x > 0 and place.y > 0
	if not visible:
		return
	var count: int = place.y
	while _pips.size() < count:
		_pips.append(_box("Pip%d" % _pips.size(), look["ahead_color"]))
	var step: float = minf(float(look["pip_step_m"]), float(look["row_width_m"]) / maxf(count - 1, 1))
	# The larger next mark and its neighbour keep a gap between them on the longest run.
	var size: float = minf(float(look["pip_size_m"]), step * 1.6 / (float(look["next_scale"]) + 1.0))
	var centre: Vector3 = look["position_m"]
	_kinds.clear()
	for i: int in _pips.size():
		var pip: MeshInstance3D = _pips[i]
		pip.visible = i < count
		if not pip.visible:
			continue
		var kind: String = DONE if i + 1 < place.x else (NEXT if i + 1 == place.x else AHEAD)
		_kinds.append(kind)
		var side: float = size * (float(look["next_scale"]) if kind == NEXT else 1.0)
		pip.scale = Vector3(side, side, 0.01)
		pip.position = centre + Vector3(step * (i - (count - 1) * 0.5), 0.0, 0.0)
		(pip.material_override as StandardMaterial3D).albedo_color = look[kind + "_color"]
	_rail.scale = Vector3(step * (count - 1) + size, size * 0.2, 0.005)
	var text: String = words_for(look, place)
	if _words.text != text:  # Label3D rebuilds its glyphs on every text assignment.
		_words.text = text


## The shown words; for tests.
func text() -> String:
	return _words.text if visible else ""


## Each shown mark's kind, left to right: `DONE`, `NEXT` or `AHEAD`; for tests.
func pip_kinds() -> PackedStringArray:
	return _kinds if visible else PackedStringArray()


## Each shown mark's centre and size, in this node's space; for tests.
func pip_boxes() -> Array[AABB]:
	var boxes: Array[AABB] = []
	for pip: MeshInstance3D in _pips:
		if pip.visible and visible:
			boxes.append(AABB(pip.position - pip.scale * 0.5, pip.scale))
	return boxes


## A unit box scaled into place, so one mesh serves every mark.
func _box(box_name: String, color: Color) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = box_name
	instance.mesh = BoxMesh.new()
	instance.material_override = ShaftPanelCard.flat_material(color)
	instance.sorting_offset = MARK_OFFSET
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


static func _numbers(value: Variant) -> Array:
	if not value is Array or (value as Array).size() != 3:
		return []
	var result: Array = []
	for part: Variant in value:
		if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
			return []
		result.append(float(part))
	return result
