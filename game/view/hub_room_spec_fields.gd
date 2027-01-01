class_name HubRoomSpecFields
extends RefCounted

## The constants and fields of `HubRoomSpec`, moved here unchanged (#2114) so
## that `hub_room_spec.gd` holds the parsing and reach checks and stays under
## the line limit as the base gets more stations and props (CRW-2, decision
## record 0012). Kept in their old order so the property list is unchanged.
## `HubRoomSpec` extends this, so every name still reads as `HubRoomSpec.X`.

const DEFAULT_FILE: String = "res://data/hub/room.json"
const STATION_IDS: Array[String] = ["craft", "fit", "crew", "launch", "coop", "dock", "transfer"]
const SHAPES: Array[String] = ["box", "cylinder", "sphere", "capsule", "prism"]
## Props may also be frames; details are merged as primitives, so they may not.
const PROP_SHAPES: Array[String] = ["box", "cylinder", "sphere", "capsule", "prism", "frame"]
const SURFACES: Array[String] = ["walls", "floor", "ceiling"]
## GFX-4: at most 8 dynamic lights in view.
const MAX_LIGHTS: int = 8
## Merging keeps the details' draw calls to one per material; this bounds the
## vertices they add.
const MAX_DETAILS: int = 96
const REQUIRED: Array[String] = ["size_m", "materials", "surfaces", "lights", "stations"]
## Optional top-level keys and their defaults.
const DEFAULTS: Dictionary = {
	"eye_height_m": 1.2,
	"centre_m": [0.0, -1.5],
	"max_station_distance_m": 1.6,
	"max_station_yaw_deg": 60.0,
	"background_color": [0.02, 0.02, 0.03],
	"ambient_color": [0.5, 0.55, 0.6],
	"ambient_energy": 0.35,
	"props": [],
	"details": [],
	"ship": {},
	"side_rooms": [],
	"floor_areas": [],
}
const MATERIAL_DEFAULTS: Dictionary = {"metallic": 0.0, "roughness": 0.8, "emission": [0.0, 0.0, 0.0],
	"emission_energy": 0.0, "wear": 0.0, "edge": 0.0, "panel_m": 0.0}
const DEFAULT_SCREEN: String = "screen"
const DEFAULT_CONSOLE: String = "console"

## Why the file was rejected, naming the field, or "".
var error: String = ""
var size: Vector3 = Vector3.ZERO
## Seat eye height above the floor.
var eye_height: float = 1.2
## The floor's centre in plan (x, z) from the eye point.
var centre: Vector2 = Vector2.ZERO
var max_station_distance: float = 1.6
var max_station_yaw_deg: float = 60.0
var background_color: Color = Color.BLACK
var ambient_color: Color = Color.WHITE
var ambient_energy: float = 0.0
## name -> {"color": Color, "metallic": float, "roughness": float, "emission": Color, "emission_energy": float}
var materials: Dictionary = {}
## "walls"/"floor"/"ceiling" -> material name.
var surfaces: Dictionary = {}
## Each {"id", "shape", "size": Vector3, "position": Vector3, "rotation": Vector3 (degrees), "material"}.
var props: Array[Dictionary] = []
## The hangar details, each as a prop.
var details: Array[Dictionary] = []
## Each `HubRoomLights.parse`'s: {"role", "type", "position": Vector3, "aim": Vector3,
## "angle": float, "color": Color, "energy": float, "range": float}.
var lights: Array[Dictionary] = []
## `HubRoomShip.parse`'s {"position": Vector3, "facing_deg", "scale"}, or empty for no ship.
var ship: Dictionary = {}
## Each {"id", "label", "position": Vector3, "screen": material name, "console": material name},
## or `HubRoomWallStation.read`'s for one on a prop.
var stations: Array[Dictionary] = []
## `HubRoomSide.parse`'s rooms off the main room.
var side_rooms: Array[Dictionary] = []
## `HubRoomFloor.parse`'s walkable areas.
var floor_areas: Array[Dictionary] = []
