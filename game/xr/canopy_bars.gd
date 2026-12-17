class_name CanopyBars
extends Node3D

## Shield and energy as two short slanted bars on the canopy frame either side
## of the aim point, each with its value as a small number (#2449, CMB-2,
## FLT-2, CMF-8, ARC-4), so the pilot reads both without looking down at the
## console. The cockpit frame builds one of these from its file's
## `canopy_bars` list as a child, so the bars move only with the frame, never
## with the head, and a preset change rebuilds them with it. The console's
## gauges stay.
##
## Everything is one unshaded multimesh, so the bars add one draw call: per
## bar a dim track, the lit fill rising from its foot, and three seven-segment
## digits whose unlit segments are folded to nothing. A value changes the fill
## and the digits steadily, with no blinking (CMF-3).
##
## View only: `show_gauges` takes this frame's `ShipGauges` snapshot, the one
## `ConsoleGauges` shows, and nothing here reads or writes the simulation
## (ARC-3, MP-2).

const NODE_NAME: String = "CanopyBars"
## The track's colour is the bar's at this brightness, so the empty part shows.
const TRACK_SHARE: float = 0.22
## Fill and digits sit this far in front of the track, metres.
const LIFT_M: float = 0.0015
## A segment's thickness as a share of its digit's height.
const STROKE_SHARE: float = 0.14
## Segments a to g of each digit 0..9: a top, b and c right, d bottom, e and
## f left, g middle.
const SEGMENTS: Array[String] = ["abcdef", "bc", "abdeg", "abcdg", "bcfg", "acdfg", "acdefg", "abc",
	"abcdefg", "abcdfg"]
## Instances per bar: track, fill and seven segments for each digit.
const PER_BAR: int = 2 + CockpitCanopyBar.DIGITS * 7

var bars: Array[CockpitCanopyBar] = []
## Frames shown since built.
var updates: int = 0
## The value each bar showed last, by id; 1 before any frame.
var shown: Dictionary[String, float] = {}
## The number each bar shows now, by id.
var numbers: Dictionary[String, int] = {}

var _pieces: MultiMeshInstance3D = null
## Each instance's transform and whether it is lit, kept here because a
## headless renderer does not store multimesh transforms for reading back.
var _transforms: Array[Transform3D] = []


func _init(list: Array[CockpitCanopyBar] = []) -> void:
	name = NODE_NAME
	bars = list
	_build()


## The bars child of `frame`, or null when its file declares none.
static func of_frame(frame: Node3D) -> CanopyBars:
	return frame.get_node_or_null(NODE_NAME) as CanopyBars if frame != null else null


## Shows `gauges` on the bars of `frame`, if it has any.
static func feed(frame: Node3D, gauges: ShipGauges) -> void:
	var canopy: CanopyBars = of_frame(frame)
	if canopy != null and gauges != null:
		canopy.show_gauges(gauges)


## Draws this frame's `gauges`; a bar is laid out again only when its value changed.
func show_gauges(gauges: ShipGauges) -> void:
	updates += 1
	for index: int in bars.size():
		var bar: CockpitCanopyBar = bars[index]
		var value: float = bar.fill(gauges.value(bar.gauge))
		if value != shown.get(bar.id, -1.0):
			_draw_value(index, value)


## The bar with `id`, or null.
func bar_named(id: String) -> CockpitCanopyBar:
	for bar: CockpitCanopyBar in bars:
		if bar.id == id:
			return bar
	return null


## The bar showing `gauge`, or null.
func bar_for(gauge: String) -> CockpitCanopyBar:
	for bar: CockpitCanopyBar in bars:
		if bar.gauge == gauge:
			return bar
	return null


## Where instance `at` of the multimesh sits, in this node's space.
func instance_transform(at: int) -> Transform3D:
	return _transforms[at]


## Number of segments lit on bar `index` now.
func lit_segments(index: int) -> int:
	var lit: int = 0
	for at: int in range(index * PER_BAR + 2, (index + 1) * PER_BAR):
		if _transforms[at].basis.determinant() != 0.0:
			lit += 1
	return lit


## The geometry nodes this draws, one draw call each.
func draw_nodes() -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	for child: Node in get_children():
		if child is GeometryInstance3D:
			found.append(child)
	return found


func _build() -> void:
	if bars.is_empty():
		return
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	multimesh.mesh = quad
	multimesh.instance_count = bars.size() * PER_BAR
	_transforms.resize(multimesh.instance_count)
	_pieces = MultiMeshInstance3D.new()
	_pieces.name = "Pieces"
	_pieces.multimesh = multimesh
	_pieces.material_override = ConsoleGaugeFace._material(Color.WHITE, true)
	_pieces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pieces)
	for index: int in bars.size():
		var bar: CockpitCanopyBar = bars[index]
		var track: Color = bar.color * TRACK_SHARE
		track.a = 1.0
		_put(index * PER_BAR, _bar_piece(bar, 0.0, 1.0), track)
		for k: int in PER_BAR - 1:
			multimesh.set_instance_color(index * PER_BAR + 1 + k, bar.color)
		_draw_value(index, 1.0)


func _draw_value(index: int, value: float) -> void:
	var bar: CockpitCanopyBar = bars[index]
	shown[bar.id] = value
	var number: int = roundi(value * 100.0)
	numbers[bar.id] = number
	var first: int = index * PER_BAR
	_put(first + 1, _bar_piece(bar, LIFT_M, value) if value > 0.0 else _folded())
	var text: String = str(number).lpad(CockpitCanopyBar.DIGITS)
	var digit_w: float = bar.digit_m * CockpitCanopyBar.DIGIT_WIDTH_SHARE
	var step: float = digit_w + bar.digit_m * CockpitCanopyBar.DIGIT_GAP_SHARE
	var centre: Vector2 = bar.number_centre()
	for d: int in CockpitCanopyBar.DIGITS:
		var lit: String = SEGMENTS[int(text[d])] if text[d] != " " else ""
		var at: Vector2 = centre + Vector2((d - (CockpitCanopyBar.DIGITS - 1) * 0.5) * step, 0.0)
		var segments: Array[Rect2] = _segment_rects(at, digit_w, bar.digit_m)
		for s: int in 7:
			var piece: Transform3D = _folded()
			if lit.contains("abcdefg"[s]):
				piece = bar.place() * _flat(segments[s].position, segments[s].size, Basis.IDENTITY)
			_put(first + 2 + d * 7 + s, piece)


## The track (`lift` 0, `share` 1) or the fill rising `share` of the bar from
## its foot, in this node's space.
func _bar_piece(bar: CockpitCanopyBar, lift: float, share: float) -> Transform3D:
	var height: float = bar.size_m.y * share
	var foot: Vector3 = bar.slant() * Vector3(0.0, -bar.size_m.y * 0.5 + height * 0.5, 0.0)
	var piece: Transform3D = _flat(Vector2(foot.x, foot.y), Vector2(bar.size_m.x, height), bar.slant())
	piece.origin.z = lift
	return bar.place() * piece


## Segments a..g of a digit centred on `at`, in the face: each rectangle's
## position is its centre, as `_flat` takes it.
static func _segment_rects(at: Vector2, width: float, height: float) -> Array[Rect2]:
	var t: float = height * STROKE_SHARE
	var half_w: float = width * 0.5
	var half_h: float = height * 0.5
	var across: Vector2 = Vector2(width, t)
	var down: Vector2 = Vector2(t, half_h)
	return [Rect2(at + Vector2(0.0, half_h - t * 0.5), across), Rect2(at + Vector2(half_w - t * 0.5, half_h * 0.5), down),
		Rect2(at + Vector2(half_w - t * 0.5, -half_h * 0.5), down), Rect2(at + Vector2(0.0, -half_h + t * 0.5), across),
		Rect2(at + Vector2(-half_w + t * 0.5, -half_h * 0.5), down), Rect2(at + Vector2(-half_w + t * 0.5, half_h * 0.5), down),
		Rect2(at, across)]


## A unit quad scaled to `size`, turned by `turn` and centred at `at`, lifted
## in front of the track.
static func _flat(at: Vector2, size: Vector2, turn: Basis) -> Transform3D:
	return Transform3D(turn * Basis.from_scale(Vector3(size.x, size.y, 1.0)), Vector3(at.x, at.y, LIFT_M))


## An instance folded to nothing: an unlit segment or an empty fill.
static func _folded() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)


func _put(at: int, transform: Transform3D, color: Variant = null) -> void:
	_transforms[at] = transform
	_pieces.multimesh.set_instance_transform(at, transform)
	if color is Color:
		_pieces.multimesh.set_instance_color(at, color)
