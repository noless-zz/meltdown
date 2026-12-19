class_name DigSceneHangar
extends RefCounted

## The carrier's hangar seen from inside (#1959), shared by the two ways a
## level is left (#2543, RUN-1, RUN-3, CRW-2): `DigScene` going deeper and
## `DockScene` going home both open on these same pieces, built from the dig's
## look (`DigSceneLook`), so the pilot sees one story with two endings. The
## floor, roof and side walls, the front wall round the open port with its
## frame, a dark seam plate beyond it and the rock strips in the port. Simple
## original shapes, no art from anywhere (NAM-3). Its walls, floor and roof wear
## the skin pack's home base pictures (`skin`, #2659). It builds nodes and reads no
## simulation state (ARC-3, MP-2).

## The pieces every path's first frame must show, in build order.
const PIECE_NAMES: Array[String] = ["Floor", "Roof", "Side", "Front", "Frame", "Seam", "Rock"]
## The pieces that wear the pack's home base pictures, and whose: the ones the
## hangar is made of. The port's frame, the seam and the rock do not.
const SKIN_TARGETS: Dictionary[String, String] = {
	"Floor": Skins.BASE_FLOOR_TARGET,
	"Roof": Skins.BASE_WALLS_TARGET,
	"Side": Skins.BASE_WALLS_TARGET,
	"Front": Skins.BASE_WALLS_TARGET,
}
const KIND_META: StringName = &"hangar_piece"
## How far back the seam plate is pushed in the sort. No piece tests depth, so
## the farther centre is drawn first, and from a raised head the lowest rock
## strip's centre is farther off than the seam's: the seam would hide it (#2723).
const SEAM_BEHIND_M: float = 10.0


## Builds the hangar under `parent` from the dig look `look`, each piece drawn
## with `material` (a Callable from a Color to a StandardMaterial3D) on render
## `layers`. Returns every piece in build order; the rock strips are the ones
## named "Rock", the last `rock_strip_count`.
static func build(parent: Node3D, look: Dictionary, material: Callable, layers: int = 1) -> Array[MeshInstance3D]:
	var built: Array[MeshInstance3D] = []
	var half: float = float(look["hangar_half_width_m"])
	var floor_y: float = float(look["floor_y_m"])
	var roof_y: float = float(look["roof_y_m"])
	var port_z: float = -float(look["port_distance_m"])
	var port_w: float = float(look["port_half_width_m"])
	var port_h: float = float(look["port_half_height_m"])
	var wall: StandardMaterial3D = material.call(look["wall_color"])
	var height: float = roof_y - floor_y
	var mid_y: float = (floor_y + roof_y) * 0.5
	var depth: float = -port_z + 1.0
	var mid_z: float = (port_z + 1.0) * 0.5
	var add: Callable = func(piece_name: String, size: Vector3, at: Vector3, with: StandardMaterial3D) -> void:
		built.append(piece(parent, piece_name, size, at, with, layers))
	add.call("Floor", Vector3(half * 2.0, 0.1, depth), Vector3(0.0, floor_y, mid_z), wall)
	add.call("Roof", Vector3(half * 2.0, 0.1, depth), Vector3(0.0, roof_y, mid_z), wall)
	for x: float in [-half, half]:
		add.call("Side", Vector3(0.1, height, depth), Vector3(x, mid_y, mid_z), wall)
	var side_w: float = half - port_w
	for sign_x: float in [-1.0, 1.0]:
		add.call("Front", Vector3(side_w, height, 0.1), Vector3(sign_x * (port_w + side_w * 0.5), mid_y, port_z), wall)
	add.call("Front", Vector3(port_w * 2.0, roof_y - port_h, 0.1), Vector3(0.0, (roof_y + port_h) * 0.5, port_z), wall)
	add.call("Front", Vector3(port_w * 2.0, -port_h - floor_y, 0.1), Vector3(0.0, (floor_y - port_h) * 0.5, port_z), wall)
	var frame: StandardMaterial3D = material.call(look["frame_color"])
	for sign_x: float in [-1.0, 1.0]:
		add.call("Frame", Vector3(0.08, port_h * 2.0 + 0.16, 0.12), Vector3(sign_x * (port_w + 0.04), 0.0, port_z + 0.05), frame)
	for sign_y: float in [-1.0, 1.0]:
		add.call("Frame", Vector3(port_w * 2.0 + 0.16, 0.08, 0.12), Vector3(0.0, sign_y * (port_h + 0.04), port_z + 0.05), frame)
	var rock_z: float = port_z - float(look["rock_behind_m"])
	add.call("Seam", Vector3(port_w * 4.0, port_h * 4.0, 0.05), Vector3(0.0, 0.0, rock_z - 0.3), material.call(look["seam_color"]))
	built[-1].sorting_offset = -SEAM_BEHIND_M
	var rock: StandardMaterial3D = material.call(look["rock_color"])
	var spacing: float = float(look["rock_spacing_m"])
	for i: int in int(look["rock_strip_count"]):
		add.call("Rock", Vector3(port_w * 3.0, spacing * 0.6, 0.1), Vector3(0.0, 0.0, rock_z), rock)
	place_rock(rock_strips(built), look, 0.0)
	return built


## The skin of the hangar `pieces` built from `look` (#2659), laid from the
## middle of each wall, so the front wall's four boxes show one picture.
static func skin(pieces: Array[MeshInstance3D], look: Dictionary) -> DigSceneSkin:
	var made: DigSceneSkin = DigSceneSkin.new()
	var middle: Vector3 = Vector3(0.0, (float(look["floor_y_m"]) + float(look["roof_y_m"])) * 0.5,
		(1.0 - float(look["port_distance_m"])) * 0.5)
	for each: MeshInstance3D in pieces:
		if SKIN_TARGETS.has(kind_of(each)):
			made.add(each, SKIN_TARGETS[kind_of(each)], middle, float(look["skin_light"]))
	made.show()
	return made


## The rock strips among `pieces`, in order.
static func rock_strips(pieces: Array[MeshInstance3D]) -> Array[MeshInstance3D]:
	var strips: Array[MeshInstance3D] = []
	for each: MeshInstance3D in pieces:
		if kind_of(each) == "Rock":
			strips.append(each)
	return strips


## Stands the rock strips `offset` metres up the shaft, wrapping round.
static func place_rock(strips: Array[MeshInstance3D], look: Dictionary, offset: float) -> void:
	var spacing: float = float(look["rock_spacing_m"])
	var count: int = strips.size()
	var bottom: float = -spacing * count * 0.5
	for i: int in count:
		strips[i].position.y = bottom + fposmod(spacing * i + offset, spacing * count)


## What each of `pieces` shows, for comparing two scenes' frames: its kind,
## where it stands in the hangar, its size and own colour, rounded to the millimetre.
static func describe(pieces: Array[MeshInstance3D]) -> Array[String]:
	var shown: Array[String] = []
	for each: MeshInstance3D in pieces:
		var kind: String = kind_of(each)
		var colour: Color = DigSceneSkin.own_color(each)
		shown.append("%s %s %s %s" % [kind, each.position.snappedf(0.001), (each.mesh as BoxMesh).size.snappedf(0.001),
			Color(colour.r, colour.g, colour.b).to_html(false)])
	return shown


## Which of `PIECE_NAMES` `shown` is; a node renamed for a clash keeps its kind.
static func kind_of(shown: Node) -> String:
	return str(shown.get_meta(KIND_META, ""))


## One unshaded box under `parent`, its name kept as its kind.
static func piece(parent: Node3D, piece_name: String, size: Vector3, at: Vector3, material: StandardMaterial3D,
		layers: int = 1) -> MeshInstance3D:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var made: MeshInstance3D = MeshInstance3D.new()
	made.name = piece_name
	made.set_meta(KIND_META, piece_name)
	made.mesh = box
	made.material_override = material
	made.position = at
	made.layers = layers
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(made)
	return made
