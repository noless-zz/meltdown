class_name ProjectileViewPool
extends Node3D

## The constants, fields and read-only queries of `ProjectileView` (CMB-1),
## moved out of it unchanged (#2113) so the file that draws the bolts stays
## under the 300-line limit as weapons and shot looks are added (M4b, M7).
## `ProjectileView` extends this, so every name here is still reached through
## it; nothing here writes simulation state (MP-2).

const NODE_NAME: String = "ProjectileView"
const BOLT_PREFIX: String = "Bolt"
const LIGHT_PREFIX: String = BoltLights.LIGHT_PREFIX
const DEFAULT_LOOK_FILE: String = ProjectileLook.DEFAULT_FILE
const MUZZLE_FLASHES_NAME: String = "MuzzleFlashes"
const IMPACT_FLASHES_NAME: String = "ImpactFlashes"
const TRAIL_NAME: String = "Trail"
## A bolt that can hit ships and ends this close to one hit the pilot, whose hit the
## cockpit shake shows: no flash in the face.
const SHIP_HIT_RADIUS_M: float = BoltImpacts.SHIP_HIT_RADIUS_M

# The fields below, `muzzles` and the two flash pools are set from the look
# file; see `ProjectileLook` for each key's meaning and range.
var bolt_length_m: float = ProjectileLook.DEFAULTS["bolt_length_m"]
var bolt_radius_m: float = ProjectileLook.DEFAULTS["bolt_radius_m"]
var emission_color: Color = ProjectileLook.DEFAULTS["emission_color"]
## Most bolts that carry a light at once; 0 turns the lights off.
var max_lights: int = ProjectileLook.DEFAULTS["max_lights"]
var light_range: float = ProjectileLook.DEFAULTS["light_range"]
## Brightness of each bolt light. The light uses `emission_color`.
var light_energy: float = ProjectileLook.DEFAULTS["light_energy"]
## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""
## Flashes at the muzzles, riding on the ship.
var muzzle_flashes: BoltFlashes = BoltFlashes.new(MUZZLE_FLASHES_NAME)
## Flashes where a bolt ended on something before its range ran out.
var impact_flashes: BoltFlashes = BoltFlashes.new(IMPACT_FLASHES_NAME)
## Sparks, scorches and hit flashes where bolts end.
var impacts: BoltImpacts = BoltImpacts.new()
## Each weapon's bolt meshes.
var meshes: BoltMeshes = BoltMeshes.new()

## Whether the level flies with friendly fire (#2744), so a ship's bolt may end on a ship.
var friendly_fire: bool = false
## The boxes drawn this frame (#1382); null draws everything.
var boxes: VisibleBoxes = null
## Where the eye looks this frame, in this node's space (#2411); null draws
## everything. A bolt and its trail wholly outside it are hidden and not posed.
var view_cone: ViewCone = null
## Bolts posed on the last `show_projectiles` (in view), and of those the ones
## whose transform moved and was written; read by tests (#2411).
var updated_last: int = 0
var posed_last: int = 0
var _bolts: Array[MeshInstance3D] = []
## Per bolt, the transform last written to it and to its trail (#2411).
var _posed: Array[Transform3D] = []
var _trail_posed: Array[Transform3D] = []
## The list drawn last call and this call's buffers, kept between calls so a
## frame builds no new array or dictionary (#2411).
var _drawn_list: Array[Projectile] = []
var _positions: Array[Vector3] = []
var _shown: Array[bool] = []
var _seen_next: Dictionary[Projectile, Vector3] = {}
var _offsets_next: Dictionary[Projectile, Vector3] = {}
var _lamps: BoltLights = null
## Each projectile shown on the last call, with the position it had when it
## was first shown. Holding it keeps its identity from being reused meanwhile.
var _first_seen: Dictionary[Projectile, Vector3] = {}
## Each ship bolt's muzzle offset from the simulated line, in this node's
## space, fixed when it was first shown; zero for robot bolts.
var _offsets: Dictionary[Projectile, Vector3] = {}
## The muzzles ship bolts are drawn from, shaped by the look file.
var muzzles: BoltMuzzles = BoltMuzzles.new()
## Each projectile shown on the last call to the weapon row it is drawn with.
var _weapons: Dictionary[Projectile, String] = {}
## The parsed look in use, with its `weapons` rows.
var _look: Dictionary = ProjectileLook.DEFAULTS
## What the bolts may end on, set by `set_scene`; read only.
var _ships: Array[ShipState] = []
var _robots: Array[RobotState] = []
var _walls: BoxUnion = null


## Parses the text of a look file; see `ProjectileLook.parse`.
static func parse_look(text: String) -> Dictionary:
	return ProjectileLook.parse(text)


## The per-weapon rows of the look in use, by weapon id.
func weapon_rows() -> Dictionary:
	return _look.get(ProjectileLook.WEAPONS_KEY, {})


## What the next `show_projectiles` reads to tell each bolt's weapon and what
## an ended bolt struck: the ships and the robots (a tick before is best, so a
## robot a bolt destroyed is still there) and the walls, null for open space.
## Read only, never written (MP-2).
func set_scene(ships: Array[ShipState], robots: Array[RobotState], walls: BoxUnion) -> void:
	_ships = ships
	_robots = robots
	_walls = walls


## Where the camera is, in this node's space; the bolts nearest to it get the
## lights on the next `show_projectiles`.
func set_viewer(at: Vector3) -> void:
	_lamps.viewer = at


## Indices of the bolts carrying a light, nearest to the viewer first.
func lit_bolts() -> Array[int]:
	return _lamps.lit_bolts()


## Number of light nodes in the pool, lit or hidden.
func light_count() -> int:
	return _lamps.count()


## The pooled light at `index`, for tests.
func light(index: int) -> OmniLight3D:
	return _lamps.light(index)


## Ship `ship`'s muzzle light (#2367), or null before its first shot.
func muzzle_light(ship: int) -> OmniLight3D:
	return _lamps.muzzle(ship)


## Number of bolt nodes in the pool, shown or hidden.
func bolt_count() -> int:
	return _bolts.size()


## The pooled bolt at `index`, for tests and for the lights that follow (#187).
func bolt(index: int) -> MeshInstance3D:
	return _bolts[index]


## The trail behind the pooled bolt at `index`.
func trail(index: int) -> MeshInstance3D:
	return _bolts[index].get_node(TRAIL_NAME) as MeshInstance3D


## A rotation whose Y axis, the bolt mesh's long axis, points along
## `direction`. The identity for a projectile at rest.
static func bolt_basis(direction: Vector3) -> Basis:
	if direction.length_squared() < 1e-12:
		return Basis.IDENTITY
	var y: Vector3 = direction.normalized()
	# Any helper axis not parallel to the flight direction will do.
	var helper: Vector3 = Vector3.UP if absf(y.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var x: Vector3 = helper.cross(y).normalized()
	return Basis(x, y, x.cross(y))
