class_name DebrisViewEntries
extends Node3D

## The constants, fields and read-only entry queries of `DebrisView` (RUN-4),
## moved out of it unchanged (#2113) so the file that decides each entry's
## look stays under the 300-line limit as debris kinds are added (M7).
## `DebrisView` extends this, so every name here is still reached through it.
## The entry states and `_states` stay in `DebrisView` with their enum.

const NODE_NAME: String = "DebrisView"
const ENTRY_PREFIX: String = "Debris"

## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""
## Times a mesh was built, for tests: meshes are built once, never per call.
var mesh_builds: int = 0

var _look: Dictionary = DebrisLook.FALLBACK
var _meshes: DebrisMeshes
var _materials: DebrisMaterials = DebrisMaterials.new()
## The boxes drawn this frame (#1382); null draws everything.
var boxes: VisibleBoxes = null
var _entries: Array[MeshInstance3D] = []
var _boxes: Array[bool] = []
var _fires: Array[bool] = []
var _caveins: Array[bool] = []
## The tick the fire glow was last set for.
var _fire_tick: int = 0
var _effects: DebrisEffects = DebrisEffects.new({}, {}, {})


## The fire and debris effects in use.
func effects() -> DebrisEffects:
	return _effects


## The look in use.
func look() -> Dictionary:
	return _look


func entry_count() -> int:
	return _entries.size()


func entry(index: int) -> MeshInstance3D:
	return _entries[index]


func entry_is_box(index: int) -> bool:
	return _boxes[index]


func entry_is_fire(index: int) -> bool:
	return _fires[index]


## Whether entry `index` is a generated cave-in, drawn as rock (#2714).
func entry_is_cavein(index: int) -> bool:
	return _caveins[index]


## Radius of the drawn sphere (or a burning fire's flame) of entry `index`,
## metres; zero for a box. Every round mesh is of unit radius, scaled.
func entry_radius(index: int) -> float:
	if _boxes[index]:
		return 0.0
	return _entries[index].scale.x


## Full size of the drawn slab of entry `index`, metres; zero for a sphere.
func entry_size(index: int) -> Vector3:
	if not _boxes[index]:
		return Vector3.ZERO
	# Every box mesh, plain or built (#2564), fills the unit box.
	return _entries[index].scale


## What entry `index` is drawn as (`HazardShapes`): its rocks, a door's panel,
## frame, ribs and stripes, or a fire's cards and bed. Empty for a plain shape.
func entry_parts(index: int) -> Dictionary:
	return _meshes.parts_of(_entries[index].mesh)


## The shared meshes in use.
func meshes() -> DebrisMeshes:
	return _meshes
