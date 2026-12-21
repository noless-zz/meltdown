class_name DebrisMeshes
extends RefCounted

## The shared meshes `DebrisView` draws every debris entry with (RUN-4). Each is
## of unit size and every node scales it to its entry, so a new radius or slab
## size never needs a new mesh, and the meshes are built once per look, never
## per call.
##
## The warnings and the held shell keep plain shapes; what has fallen or is
## burning looks like the thing it is (#2564, `HazardShapes`): a heap of rocks,
## a framed door with ribs and warning stripes, flame cards over a bed. Each is
## one surface, so a piece never adds a draw.

## Cave-in sizes kept at once; past it the kept ones are let go, as a new level
## brings its own.
const MAX_CAVEIN_SIZES: int = 16

## Times a mesh was built, for tests.
var builds: int = 0
## The `DebrisLook` shape keys these meshes were built from.
var shape: Dictionary = {}
## A rock about to fall: a whole sphere warning.
var rock: SphereMesh
## A held, cracked shell: fewer facets read as a broken one.
var cracked: SphereMesh
## A blast door or collapsed ceiling about to come down: a plain box warning.
var slab: BoxMesh
## Fallen rock: heaps of rocks inside the unit sphere, picked per entry.
var rubble: Array[ArrayMesh] = []
## A fallen slab or shut door in the unit box, thinnest along x, y and z.
var doors: Array[ArrayMesh] = []
## A generated cave-in's slab of rocks in the unit box, by its size in
## millimetres (#2714): its rocks are laid out in metres, so each size is built
## once, the first time it is drawn. A level has at most a few.
var caveins: Dictionary[Vector3i, ArrayMesh] = {}
## A burning fire sphere: flame cards filling the unit sphere.
var flame: ArrayMesh
## A burning fire box: the same cards in the unit box.
var flame_box: ArrayMesh

## What each built mesh is made of (`HazardShapes`), by mesh.
var _parts: Dictionary = {}
## The look the meshes are built from, for the cave-ins built later.
var _look: Dictionary = {}


func _init(look: Dictionary = DebrisLook.FALLBACK) -> void:
	shape = DebrisLook.shape_of(look)
	_look = look
	rock = _build_sphere(10, 5)
	cracked = _build_sphere(5, 3)
	slab = BoxMesh.new()
	slab.size = Vector3.ONE
	builds += 1
	for variant: int in int(look["rubble_variants"]):
		rubble.append(_keep(HazardShapes.rubble(look, variant)))
	for axis: int in 3:
		doors.append(_keep(HazardShapes.door(look, axis)))
	flame = _keep(HazardShapes.flame(look, 1.0))
	flame_box = _keep(HazardShapes.flame(look, 0.5))


## The heap for an entry at `position_m`; the same place always gets the same one.
func rubble_for(position_m: Vector3) -> ArrayMesh:
	return rubble[HazardShapes.seed_of(position_m) % rubble.size()]


## The door for a slab of `size_m`, its panel across the slab's thinnest side.
func door_for(size_m: Vector3) -> ArrayMesh:
	return doors[size_m.min_axis_index()]


## The rock slab for a generated cave-in of `size_m` (#2714), built on first use.
func cavein_for(size_m: Vector3) -> ArrayMesh:
	var key: Vector3i = Vector3i((size_m * 1000.0).round())
	if not caveins.has(key):
		if caveins.size() >= MAX_CAVEIN_SIZES:
			for mesh: ArrayMesh in caveins.values():
				_parts.erase(mesh)
			caveins.clear()
		caveins[key] = _keep(HazardRocks.slab(_look, Vector3(key) / 1000.0))
	return caveins[key]


## What `mesh` is made of (`HazardShapes`); empty for a plain shape.
func parts_of(mesh: Mesh) -> Dictionary:
	return _parts.get(mesh, {})


func _keep(built: Dictionary) -> ArrayMesh:
	var mesh: ArrayMesh = built["mesh"]
	_parts[mesh] = built["parts"]
	builds += 1
	return mesh


## A unit sphere; each node's scale is its entry's radius.
func _build_sphere(segments: int, rings: int) -> SphereMesh:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = segments
	sphere.rings = rings
	builds += 1
	return sphere
