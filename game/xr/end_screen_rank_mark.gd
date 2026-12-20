class_name EndScreenRankMark
extends Node3D

## The rank of the miners an escape brought out, beside their count (#2729,
## CRW-4, SLV-3, ARC-4): the plate and bars a miner of that rank wears on the
## chest in the home base's tavern (`HubTavernRanks`), drawn flat and facing +Z.
## Shapes, places and colours are read from the crowd's file, never copied, so
## what the pilot learns here is what he finds at the base. The bars run from
## right to left, as they do for someone looking at the miner.
##
## The plate is nearly as dark as the screens' board, so a thin edge is drawn
## round it: without one a single bar after the count reads as a digit.
##
## It is `height_m` tall with its middle on the node, whatever the file's sizes,
## and `width_m` wide for every rank, because the plate always shows whole.
## Nothing in it moves (CMF-3).

const EDGE_NAME: String = "Edge"
const PLATE_NAME: String = "Plate"
const BAR_NAME: String = "Bar"
## The bars' step in front of the plate, as between a `HubIcon`'s parts.
const LAYER_STEP_M: float = HubIcon.LAYER_STEP_M
## The edge's width as a share of the mark's height, and how far its colour is darkened.
const EDGE_SHARE: float = 0.05
const EDGE_DARK: float = 0.35

var width_m: float = 0.0
var _bars: Array[MeshInstance3D] = []


## `edge_color` is the screen's own words' colour; the edge is a darker shade of it.
func _init(rank: int, height_m: float, crowd: HubTavernCrowdSpec, edge_color: Color = Color.WHITE) -> void:
	var frame: Rect2 = _frame(crowd.ranks)
	var edge: float = height_m * EDGE_SHARE
	var scaled_by: float = (height_m - edge * 2.0) / frame.size.y
	width_m = width_for(height_m, crowd)
	_add(EDGE_NAME, Rect2(Vector2(width_m, height_m) * -0.5, Vector2(width_m, height_m)), edge_color.darkened(EDGE_DARK), 0)
	var worn: Array[Dictionary] = crowd.ranks.worn(rank)
	for i: int in worn.size():
		var front: Rect2 = _front(worn[i])
		var at: Rect2 = Rect2((front.position - frame.get_center()) * scaled_by, front.size * scaled_by)
		var piece: MeshInstance3D = _add(PLATE_NAME if i == 0 else "%s%d" % [BAR_NAME, i], at,
			_color(crowd, worn[i], rank), mini(i + 1, 2))
		if i > 0:
			_bars.append(piece)


## How wide a mark `height_m` tall is.
static func width_for(height_m: float, crowd: HubTavernCrowdSpec) -> float:
	var frame: Rect2 = _frame(crowd.ranks)
	var edge: float = height_m * EDGE_SHARE
	return (height_m - edge * 2.0) * frame.size.x / frame.size.y + edge * 2.0


func bar_count() -> int:
	return _bars.size()


## The colour each bar is drawn in, the first rank's bar first.
func bar_colors() -> Array[Color]:
	var found: Array[Color] = []
	for bar: MeshInstance3D in _bars:
		found.append((bar.material_override as StandardMaterial3D).albedo_color)
	return found


## One flat piece filling `at`, drawn over those of a lower `layer`.
func _add(piece_name: String, at: Rect2, color: Color, layer: int) -> MeshInstance3D:
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.name = piece_name
	var quad: QuadMesh = QuadMesh.new()
	quad.size = at.size
	piece.mesh = quad
	piece.position = Vector3(at.get_center().x, at.get_center().y, LAYER_STEP_M * layer)
	piece.material_override = EndScreenIconRows.over_fade_material(color)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# With no depth test the sorting alone keeps a bar over the plate, and a
	# turned head can put a bar's middle farther away than the plate's.
	piece.sorting_offset = width_m * layer
	add_child(piece)
	return piece


static func _color(crowd: HubTavernCrowdSpec, piece: Dictionary, rank: int) -> Color:
	var paint: int = piece["paint"]
	if paint == HubTavernCrowdSpec.RANK:
		return crowd.ranks.colours[crowd.ranks.shown(rank) - 1]
	# A plate in the role's own colour has no role here: these miners have none yet.
	return crowd.paints[paint] if paint < crowd.paints.size() else crowd.other_role


## The plate and every bar, worn or not, so a mark keeps its size at every rank.
static func _frame(ranks: HubTavernRanks) -> Rect2:
	var frame: Rect2 = _front(ranks.plate)
	for bar: Dictionary in ranks.bars:
		frame = frame.merge(_front(bar))
	return frame


## A chest piece as seen from in front of the miner, who faces -Z: x is turned round.
static func _front(piece: Dictionary) -> Rect2:
	var size: Vector3 = piece["size"]
	var centre: Vector3 = piece["centre"]
	return Rect2(-centre.x - size.x * 0.5, centre.y - size.y * 0.5, size.x, size.y)
