class_name CrewMarks
extends Node3D

## What a teammate's ship shows of its pilot in co-op (#2306, MP-10, GFX-2):
## a helmet at the cockpit's eye, turned where the pilot looks and seen through
## the canopy; the ship's headlight while it is on; and the map hologram while
## the pilot holds it up. Hung on a `ShipModel`, so it moves with the ship.
##
## It is handed the headlight switch, a head direction in the ship's frame and
## the held map, and nothing else: it reads no simulation object and writes
## none (MP-2). Its headlight goes to the `LightBudget` like every other
## lamp, casts no shadow (only the own headlight does, GFX-4), and the budget
## decides whether it is lit when several ships crowd the view.

const NODE_NAME: String = "Crew"
## Where the eye sits when a look has no canopy, metres in the ship's frame.
const DEFAULT_EYE: Vector3 = Vector3(0.0, 0.22, -0.3)

var _look: Dictionary = CrewLook.FALLBACK
var _head: Node3D = Node3D.new()
var _helmet: MeshInstance3D = MeshInstance3D.new()
var _visor: MeshInstance3D = MeshInstance3D.new()
var _map: MeshInstance3D = MeshInstance3D.new()
var _headlight: SpotLight3D = SpotLight3D.new()
var _mark: PilotMark = PilotMark.create()
var _facing: Vector3 = Vector3.FORWARD
var _shown_once: bool = false


## Marks for a ship drawn with `ship_look`, numbers from `look` (the shipped
## crew look when empty).
static func create(ship_look: ShipLook, look: Dictionary = {}) -> CrewMarks:
	var marks: CrewMarks = CrewMarks.new()
	marks._build(ship_look, look if not look.is_empty() else CrewLook.load_file())
	return marks


## Shows the pilot looking along `head` (ship frame, forward is -Z), the
## headlight lit or dark, and the map held up or not. The helmet covers
## `head_blend` of the way to a new head each call, so heads arriving ten times
## a second turn it smoothly; the first call snaps.
func show_crew(headlight_on: bool, head: Vector3, map_held: bool) -> void:
	var target: Vector3 = head.normalized() if head.length_squared() > 0.0 else Vector3.FORWARD
	var blend: float = 1.0 if not _shown_once else float(_look["head_blend"])
	_facing = _facing.slerp(target, blend) if not _facing.is_equal_approx(-target) else target
	_shown_once = true
	_head.basis = facing_basis(_facing)
	_map.visible = map_held
	LightBudget.want(_headlight, float(_look["headlight_energy"]) if headlight_on else 0.0)
	_headlight.visible = headlight_on


## Shows the word over the ship for the pilot's `state` (`PilotMark`), "" for none (#2393).
func show_mark(state: String) -> void:
	_mark.show_state(state)


## Shows over the ship that its pilot talks (`PilotMark.HEARD` or `TOO_FAR`), "" for not (#3272).
func show_talking(how: String) -> void:
	_mark.show_talking(how)


func mark() -> PilotMark:
	return _mark


## Where the helmet looks now, in the ship's frame.
func facing() -> Vector3:
	return _facing


func helmet() -> MeshInstance3D:
	return _helmet


func held_map() -> MeshInstance3D:
	return _map


func headlight() -> SpotLight3D:
	return _headlight


## A basis whose -Z is `direction`, keeping the ship's up where it can.
static func facing_basis(direction: Vector3) -> Basis:
	var up: Vector3 = Vector3.UP if absf(direction.normalized().dot(Vector3.UP)) < 0.99 else Vector3.BACK
	return Basis.looking_at(direction, up)


func _build(ship_look: ShipLook, look: Dictionary) -> void:
	name = NODE_NAME
	_look = look
	var glow: Color = ship_look.look["engine"]["color"] if ship_look != null else Color(0.35, 0.75, 1.0)
	var canopies: Dictionary = ship_look.look.get(ShipLook.CANOPIES, {}) if ship_look != null else {}
	_head.name = "Head"
	_head.position = canopies.get("eye_m", DEFAULT_EYE)
	add_child(_head)
	var helmet_mesh: SphereMesh = SphereMesh.new()
	helmet_mesh.radius = float(look["helmet_radius_m"])
	helmet_mesh.height = helmet_mesh.radius * 2.0
	_helmet.name = "Helmet"
	_helmet.mesh = helmet_mesh
	_helmet.material_override = ship_look.material(ShipModel.HULL) if ship_look != null \
			and (ship_look.look["materials"] as Dictionary).has(ShipModel.HULL) else null
	_head.add_child(_helmet)
	var visor_mesh: BoxMesh = BoxMesh.new()
	visor_mesh.size = Vector3(1.4, 0.5, 0.3) * helmet_mesh.radius
	_visor.name = "Visor"
	_visor.mesh = visor_mesh
	_visor.position = Vector3(0.0, 0.0, -helmet_mesh.radius * 0.85)
	_visor.material_override = _glow_material(glow, float(look["visor_glow"]))
	_head.add_child(_visor)
	var map_mesh: SphereMesh = SphereMesh.new()
	map_mesh.radius = float(look["map_size_m"]) * 0.5
	map_mesh.height = map_mesh.radius * 2.0
	_map.name = "HeldMap"
	_map.mesh = map_mesh
	_map.position = _head.position + Vector3(0.0, -float(look["map_below_m"]), -float(look["map_ahead_m"]))
	_map.material_override = _glow_material(glow, float(look["map_glow"]), 0.45)
	_map.visible = false
	add_child(_map)
	_headlight.name = "Headlight"
	_headlight.position = Vector3(0.0, 0.0, -float(look["headlight_ahead_m"]))
	_headlight.spot_range = float(look["headlight_range_m"])
	_headlight.spot_angle = float(look["headlight_angle_deg"])
	_headlight.shadow_enabled = false
	add_child(_headlight)
	LightBudget.want(_headlight, 0.0)
	_headlight.visible = false
	add_child(_mark)


static func _glow_material(color: Color, energy: float, alpha: float = 1.0) -> StandardMaterial3D:
	var made: StandardMaterial3D = StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.albedo_color = Color(color, alpha)
	made.emission_enabled = true
	made.emission = color
	made.emission_energy_multiplier = energy
	if alpha < 1.0:
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return made
