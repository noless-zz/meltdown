class_name HubFittingView
extends Node3D

## What the Fitting Bay's card beside the ship draws besides its words (#1366,
## #1385, #3039, CRF-4, CRW-2): the ship's numbers as bars while a pin is picked,
## or what the item pointed at would change, as a `HubBoardView` held here. The
## pins and what fits them are on the ship itself (`HubShipMounts`,
## `HubFitFloat`), so nothing on the card is picked by the aim.
##
## It draws `HubText.drawing()`'s data and nothing else: it reads no profile,
## writes no simulation state (MP-2) and reads no comfort setting (ARC-3). Hung
## on the station's `HubStationScreen`, so it grows with the words. The card's
## words are `HubStationList`'s.

const NODE_NAME: String = "FittingView"

## The bars, hidden while the drawing has none.
var board: HubBoardView


func _init(icons: HubIcons, screen: Dictionary, layers: int = 1) -> void:
	name = NODE_NAME
	board = HubBoardView.new(icons, screen, layers)
	board.visible = false
	add_child(board)


## Draws `drawing` (`HubFitBay.drawing`) on a face of `face` metres; `shown` and
## `first` are the screen's row lines, which the bars stand clear of.
func show_drawing(drawing: Dictionary, shown: Array[Dictionary], first: int, face: Vector2) -> void:
	visible = true
	var bars: Dictionary = drawing.get("board", {})
	board.visible = not bars.is_empty()
	if board.visible:
		board.show_drawing(bars, shown, first, face)


## Frees the pieces no drawing used since the last call (`HubKept.forget_unseen`).
func forget_unseen() -> int:
	return board.forget_unseen()


func kept_count() -> int:
	return board.kept_count()


## The aim picks on the ship, never on the card.
func can_point() -> bool:
	return false


func point_on(_origin: Vector3, _direction: Vector3, _ancestor: Node) -> Variant:
	return null
