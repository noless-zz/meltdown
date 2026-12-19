class_name LevelViewParts
extends Node3D

## The reading half of `LevelView` (#2147): what the last `build` made (box
## nodes, their walls and bevels meshes, the quads, the bake and the
## visibility graph) and the accessors that read it. A base class of its own so
## `level_view.gd` stays under 300 lines as themes and room-and-portal work
## grow the level drawing (GFX-3); `LevelView` extends it, so every name here
## still answers through `LevelView`. Only `LevelView` fills these fields.

const WALLS_NAME: String = "Walls"
const BEVELS_NAME: String = "Bevels"
## Render layer 18, the only one the mine's walls and the test tunnel's are
## drawn on (#2621, PRF-2). Cameras and lights take every layer unless told
## otherwise, so the one light that must not cost the walls anything, the
## cockpit's own lamp, leaves this layer out (`CockpitMaterials.light`).
const WALLS_LAYER_BIT: int = 1 << 17

var _quads: Array[Dictionary] = []
var _frames: Array[Dictionary] = []
var _bevels: Array[Dictionary] = []
var _bake: AmbientBake = null
var _wall_pieces: int = 0
var _boxes: Array[Node3D] = []
var _visibility: LevelVisibility = null
var _shown: VisibleBoxes = VisibleBoxes.new()


## The node of box `index` of the last `build`, or null.
func box_node(index: int) -> Node3D:
	return _boxes[index] if index >= 0 and index < _boxes.size() else null


func box_count() -> int:
	return _boxes.size()


## The walls (and frames) mesh of box `index`, or null when it has none.
func walls_of(index: int) -> MeshInstance3D:
	var box: Node3D = box_node(index)
	return box.get_node_or_null(WALLS_NAME) as MeshInstance3D if box != null else null


## The bevels mesh of box `index`, or null when it has none.
func bevels_of(index: int) -> MeshInstance3D:
	var box: Node3D = box_node(index)
	return box.get_node_or_null(BEVELS_NAME) as MeshInstance3D if box != null else null


## The props mesh of box `index` (`RoomPropMeshes`, #2366), or null when it has none.
func props_of(index: int) -> MeshInstance3D:
	var box: Node3D = box_node(index)
	return box.get_node_or_null(RoomPropMeshes.NODE_NAME) as MeshInstance3D if box != null else null


## Draw calls box `index`'s props add: one per prop material in the room.
func prop_surfaces_of(index: int) -> int:
	return RoomPropMeshes.surfaces(props_of(index))


## Surfaces (one draw call each) that box `index` draws for its walls and
## bevels; its props are counted apart (`prop_surfaces_of`).
func surfaces_of(index: int) -> int:
	var count: int = 0
	for part: MeshInstance3D in [walls_of(index), bevels_of(index)]:
		if part != null and part.mesh != null:
			count += part.mesh.get_surface_count()
	return count


## The visibility graph of the last `build`.
func visibility() -> LevelVisibility:
	return _visibility


## Which boxes the last cull showed, for the views of things in the mine.
func shown_boxes() -> VisibleBoxes:
	return _shown


## The wall quads of the last `build`, in `LevelFaces` layout.
func quads() -> Array[Dictionary]:
	return _quads


## The bake of the last `build`, or null when the walls take the global ambient.
func ambient_bake() -> AmbientBake:
	return _bake


## Wall and frame quads the last `build` drew, after the bake cut some into pieces.
func wall_pieces() -> int:
	return _wall_pieces


## The opening frames of the last `build`, in `LevelFaces` layout.
func frames() -> Array[Dictionary]:
	return _frames


## The edge bevels of the last `build`, in `LevelBevels` layout.
func bevels() -> Array[Dictionary]:
	return _bevels
