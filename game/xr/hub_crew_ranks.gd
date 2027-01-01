class_name HubCrewRanks
extends Node3D

## The selected role's ranks on the Crew station's card (#2715, part of #2550;
## CRW-1, CRW-2, CRW-4, ARC-4). With 37 miners in the tavern nobody counts
## chest bars, so the card says it instead: for each rank the role holds,
## lowest first, the plate and bars a miner of that rank wears in the tavern
## (`HubTavernRanks`, read from the crowd's file and never copied) and how many
## hold it ("×3"). No sentence: marks and numbers (#1539). A rank nobody holds
## shows nothing.
##
## It hangs on the card (`HubItemCardView`) under its last row, so it shows and
## hides with the card, and runs left to right, starting a new line when the
## next mark and count would leave the card box. Marks are a card icon tall and
## counts are in the card's own font, so both are held to #1359 by the
## template's own limits. Each rank's mark and count are made once and kept
## (#1537). Presentation only: it reads the hub text's card (MP-2) and no
## comfort setting (ARC-3).

const NODE_NAME: String = "Ranks"
const MARK_PREFIX: String = "Rank"
const COUNT_PREFIX: String = "Count"
## As `EndScreenRankMark`: the plate is nearly as dark as the screen, so a thin
## edge in a dark shade of the words' colour goes round it.
const EDGE_SHARE: float = 0.05
const EDGE_DARK: float = 0.35
## Edge, plate and bars stand in front of each other, behind the card's words.
const EDGE_Z_M: float = HubCardWords.PLATE_Z_M
const STEP_Z_M: float = 0.0008
## Space between one rank's count and the next rank's mark, in item gaps.
const GROUP_GAPS: float = 3.0

var _screen: Dictionary
var _template: Dictionary
var _layers: int
var _crowd: HubTavernCrowdSpec
var _marks: Dictionary[int, Node3D] = {}
var _counts: Dictionary[int, Label3D] = {}
## What is shown: {"rank", "text", "rect" (the mark's, face metres), "count_rect"}.
var _placed: Array[Dictionary] = []
var _asked: Array = []
var _asked_top: float = NAN


func _init(screen: Dictionary, layers: int, template: Dictionary = HubStationTemplate.load_file(),
		crowd: HubTavernCrowdSpec = null) -> void:
	name = NODE_NAME
	_screen = screen
	_template = template
	_layers = layers
	_crowd = crowd if crowd != null else HubTavernCrowdSpec.load_shipped()


## Shows `ranks` (`HubCrewFigures.card`'s) from `top` down, face metres; an
## empty list shows nothing. The same list at the same place is left as it is.
func show_ranks(ranks: Array, top: float) -> void:
	if ranks == _asked and is_equal_approx(top, _asked_top):
		return
	_asked = ranks.duplicate(true)
	_asked_top = top
	_placed.clear()
	for mark: Node3D in _marks.values():
		mark.visible = false
	for count: Label3D in _counts.values():
		count.visible = false
	if _crowd.error != "":
		return
	var box: Rect2 = HubStationTemplate.card_rect(_template)
	var height: float = mark_height()
	var line: float = maxf(height, HubCardWords.line_m(_screen, font_size()))
	var gap: float = _template["item_gap_m"]
	var x: float = box.position.x
	var middle: float = top - line * 0.5
	for entry: Variant in ranks:
		var rank: int = int((entry as Dictionary)["rank"])
		var text: String = str((entry as Dictionary)["text"])
		var width: float = mark_width()
		var across: float = HubCardWords.width(text, _screen, font_size())
		if x > box.position.x and x + width + gap + across > box.end.x:
			x = box.position.x
			middle -= line + float(_template["row_gap_m"])
		var shown: Node3D = _mark(rank)
		shown.position = Vector3(x + width * 0.5, middle, 0.0)
		shown.visible = true
		var count: Label3D = _count(rank)
		HubCardWords.put(count, text, x + width + gap, middle, _screen)
		_placed.append({"rank": rank, "text": text, "rect": Rect2(x, middle - height * 0.5, width, height),
			"count_rect": Rect2(x + width + gap, middle - line * 0.5, across, line)})
		x += width + gap + across + gap * GROUP_GAPS


## What is shown, in order: {"rank", "text", "rect", "count_rect"} (face metres).
func placed() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_visible_in_tree():
		out.assign(_placed.duplicate(true))
	return out


## Each shown mark's bar colours, the first rank's bar first, by rank.
func bar_colors(rank: int) -> Array[Color]:
	var found: Array[Color] = []
	var mark: Node3D = _marks.get(rank)
	if mark == null or not mark.visible:
		return found
	for piece: Node in mark.get_children():
		if piece.name.begins_with("Bar"):
			found.append(((piece as MeshInstance3D).material_override as StandardMaterial3D).albedo_color)
	return found


func font_size() -> int:
	return int(_template["card_font_size"])


func mark_height() -> float:
	return _template["card_icon_m"]


## Every mark is as wide as the plate, whatever its rank.
func mark_width() -> float:
	return _width(mark_height(), _crowd)


## What is wrong with what is shown, or "": a mark or count outside the card
## box, or a count in letters smaller than the card's.
func problem() -> String:
	var box: Rect2 = HubStationTemplate.card_rect(_template).grow(0.0001)
	for shown: Dictionary in _placed:
		for key: String in ["rect", "count_rect"]:
			if not box.encloses(shown[key]):
				return "rank %d's %s %s leaves the card box %s" % [shown["rank"], key, shown[key], box]
		if (_counts[int(shown["rank"])]).font_size < font_size():
			return "rank %d's count is in letters smaller than the card's" % shown["rank"]
	return ""


func _count(rank: int) -> Label3D:
	if not _counts.has(rank):
		_counts[rank] = HubCardWords.label("%s%d" % [COUNT_PREFIX, rank], _screen["text_color"], false, _screen,
			font_size(), _layers)
		add_child(_counts[rank])
	return _counts[rank]


## The mark of `rank`, made the first time it is asked for.
func _mark(rank: int) -> Node3D:
	if not _marks.has(rank):
		_marks[rank] = mark_of(rank, mark_height(), _crowd, _screen["text_color"], _layers)
		add_child(_marks[rank])
	return _marks[rank]


## A mark of `rank`, `height` metres tall with its middle on the node, as `crowd`'s miners
## wear it; `words` is the colour of the screen's words (#3337: the transfer terminal's too).
static func mark_of(rank: int, height: float, crowd: HubTavernCrowdSpec, words: Color, layers: int) -> Node3D:
	var made: Node3D = Node3D.new()
	made.name = "%s%d" % [MARK_PREFIX, rank]
	var edge: float = height * EDGE_SHARE
	var frame: Rect2 = _frame(crowd)
	var width: float = _width(height, crowd)
	var scaled_by: float = (height - edge * 2.0) / frame.size.y
	made.add_child(HubFlat.box(Vector3(0.0, 0.0, EDGE_Z_M), Vector3(width, height, HubIcon.THICK_M),
		words.darkened(EDGE_DARK), layers, "Edge"))
	var worn: Array[Dictionary] = crowd.ranks.worn(rank)
	for i: int in worn.size():
		var front: Rect2 = _front(worn[i])
		var middle: Vector2 = (front.get_center() - frame.get_center()) * scaled_by
		made.add_child(HubFlat.box(Vector3(middle.x, middle.y, EDGE_Z_M + STEP_Z_M * float(mini(i + 1, 2))),
			Vector3(front.size.x * scaled_by, front.size.y * scaled_by, HubIcon.THICK_M), _color(crowd, worn[i], rank),
			layers, "Plate" if i == 0 else "Bar%d" % i))
	return made


static func _width(height: float, crowd: HubTavernCrowdSpec) -> float:
	var frame: Rect2 = _frame(crowd)
	var edge: float = height * EDGE_SHARE
	return (height - edge * 2.0) * frame.size.x / frame.size.y + edge * 2.0


static func _color(crowd: HubTavernCrowdSpec, piece: Dictionary, rank: int) -> Color:
	var paint: int = piece["paint"]
	if paint == HubTavernCrowdSpec.RANK:
		return crowd.ranks.colours[crowd.ranks.shown(rank) - 1]
	return crowd.paints[paint] if paint < crowd.paints.size() else crowd.other_role


## The plate and every bar, worn or not, so every mark is the same size.
static func _frame(crowd: HubTavernCrowdSpec) -> Rect2:
	var frame: Rect2 = _front(crowd.ranks.plate)
	for bar: Dictionary in crowd.ranks.bars:
		frame = frame.merge(_front(bar))
	return frame


## A chest piece as seen from in front of the miner, who faces -Z: x is turned
## round, so the bars run as they do on a miner facing the pilot.
static func _front(piece: Dictionary) -> Rect2:
	var size: Vector3 = piece["size"]
	var centre: Vector3 = piece["centre"]
	return Rect2(-centre.x - size.x * 0.5, centre.y - size.y * 0.5, size.x, size.y)
