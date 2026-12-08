class_name SkinPreviewProps
extends RefCounted

## What a skin preview view places beside the skinned surfaces so SKN-2's
## "hazards, pickups and robots stay readable under every pack" can be judged
## by eye (#1816): each is drawn by the game's own view (`RobotView`,
## `SalvageView`, `DebrisView`, `ReactorView`, `ProjectileView`'s bolts), so
## it looks exactly as it does in a run. In a mine view of `preview_views.json`:
##
##     "props": [{"kind": "robot" | "pickup" | "hazard" | "reactor" | "shot", "id": "<name>",
##       "position": [x, y, z], "radius": metres (hazards and reactors, optional),
##       "turn_deg": degrees (robots and pickups, optional)}]
##
## A robot's id is a robot data file (`data/robots/<id>.json`) and it faces
## the camera, awake and unhurt; `turn_deg` turns it that far to its left
## about its up from there (90 shows its right side, 180 its back), so a
## skin pack can be judged on every side of it (#1984). A pickup's id is a part of the salvage look
## (`view/salvage_look.json`); `turn_deg` turns it about its up from where a
## drop's spin starts (90 shows a gun's left side, -90 its right, #1986). A
## shot's id is a weapon row of `view/projectile_look.json`: its head and a
## full trail, flying to the viewer's right (#1986). A hazard's id is one of `HAZARDS`, meltdown
## debris in the look it has in the game. A reactor's id is one of `REACTORS`:
## `live`, at full hull and pulsing, or `wreck`, destroyed and burning with
## its meltdown running (#1985); its pipes run to the view's walls. Presentation only (ARC-3, MP-2): the
## states built here belong to no simulation and nothing reads them back.

const KINDS: Array[String] = ["robot", "pickup", "hazard", "reactor", "shot"]
const KEYS: Array[String] = ["kind", "id", "position", "radius", "turn_deg"]
const ROBOT_DIR: String = "res://data/robots"
## Hazard id to the debris entry drawn for it: a fire burning since its fall,
## or a rock in its warning look, about to fall.
const HAZARDS: Dictionary[String, Dictionary] = {
	"fire": {"kind": MeltdownFire.KIND_FIRE, "seconds_to_fall": 0.0},
	"falling_rock": {"kind": "", "seconds_to_fall": 0.5},
}
const DEFAULT_RADIUS_M: float = 0.8
## Reactor id to whether it is the wreck.
const REACTORS: Dictionary[String, bool] = {"live": false, "wreck": true}
const DEFAULT_REACTOR_RADIUS_M: float = 1.5
## Seconds left of the wreck's meltdown: past the urgent last half minute, so
## the light flickers as it does for most of a meltdown.
const WRECK_SECONDS_LEFT: float = 60.0


## The checked props of a view (`raw` is its "props" value, or null for none):
## [{"kind", "id", "position": Vector3, "radius": float, "turn_deg": float}], or a String naming
## the problem.
static func parse(raw: Variant) -> Variant:
	var props: Array[Dictionary] = []
	if raw == null:
		return props
	if typeof(raw) != TYPE_ARRAY:
		return "\"props\" must be a list"
	var pickups: Dictionary = SalvageView.parse_look(FileAccess.get_file_as_string(SalvageView.DEFAULT_LOOK_FILE))
	var shots: Dictionary = ProjectileLook.parse(FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE))
	for index: int in (raw as Array).size():
		var prop: Variant = _prop(raw[index], pickups.get("parts", {}), shots.get(ProjectileLook.WEAPONS_KEY, {}))
		if prop is String:
			return "props[%d]: %s" % [index, prop]
		props.append(prop)
	return props


## Draws `props` under `parent`, robots facing `eye` and reactors' pipes run
## to `walls` when given. Returns "" or why one could not be drawn.
static func build(props: Array[Dictionary], parent: Node3D, eye: Vector3, walls: BoxUnion = null) -> String:
	var robots: Array[RobotState] = []
	## Turn in degrees to the pickups drawn at it.
	var pickups: Dictionary[float, Array] = {}
	var shots: Array[Dictionary] = []
	var at: Array[Vector3] = []
	var radii: Array[float] = []
	var never: Array[bool] = []
	var falls: Array[float] = []
	var sizes: Array[Vector3] = []
	var kinds: Array[String] = []
	for prop: Dictionary in props:
		var position: Vector3 = prop["position"]
		match String(prop["kind"]):
			"robot":
				var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(_robot_file(prop["id"])))
				if def.error != "":
					return "robot %s: %s" % [prop["id"], def.error]
				var facing: Basis = Basis.IDENTITY if eye.is_equal_approx(position) \
						else Basis.looking_at(eye - position, Vector3.UP)
				facing = facing * Basis(Vector3.UP, deg_to_rad(float(prop["turn_deg"])))
				var robot: RobotState = RobotState.new(def, position, facing)
				robot.awake = true  # Awake, so its eye is lit as when it hunts the ship.
				robots.append(robot)
			"pickup":
				var turn: float = float(prop["turn_deg"])
				if not pickups.has(turn):
					pickups[turn] = []
				pickups[turn].append(SalvageItem.new(String(prop["id"]), position))
			"shot":
				shots.append(prop)
			"hazard":
				var hazard: Dictionary = HAZARDS[prop["id"]]
				at.append(position)
				radii.append(float(prop["radius"]))
				never.append(false)
				falls.append(float(hazard["seconds_to_fall"]))
				sizes.append(Vector3.ZERO)
				kinds.append(String(hazard["kind"]))
			"reactor":
				var reactor: ReactorView = ReactorView.new()
				parent.add_child(reactor)
				var wreck: bool = REACTORS[prop["id"]]
				reactor.show_state(position, float(prop["radius"]), 0.0 if wreck else 1.0, wreck,
						WRECK_SECONDS_LEFT if wreck else 0.0)
				if walls != null:
					reactor.fit_pipes(walls)
	if not robots.is_empty():
		var robot_view: RobotView = RobotView.new()
		parent.add_child(robot_view)
		robot_view.show_robots(robots, robots, 1.0)
	for turn: float in pickups:
		var salvage_view: SalvageView = SalvageView.new()
		parent.add_child(salvage_view)
		salvage_view.spin_angle = deg_to_rad(turn)
		salvage_view.set_process(false)  # Held still, so each side can be judged.
		var items: Array[SalvageItem] = []
		items.assign(pickups[turn])
		salvage_view.show_salvage(items, items, 1.0)
	if not shots.is_empty():
		_build_shots(shots, parent)
	if not at.is_empty():
		var debris_view: DebrisView = DebrisView.new()
		parent.add_child(debris_view)
		# Neither solid nor held: a fire burns from its fall, a rock shows its warning.
		debris_view.show_debris(at, radii, never, never, falls, sizes, kinds)
	return ""


## Each shot's head and full trail, as `ProjectileView` draws a bolt in flight,
## flying along +X.
static func _build_shots(shots: Array[Dictionary], parent: Node3D) -> void:
	var bolts: ProjectileView = ProjectileView.new()
	parent.add_child(bolts)
	for prop: Dictionary in shots:
		var id: String = prop["id"]
		var look: Dictionary = bolts.meshes.look(id)
		var head: MeshInstance3D = MeshInstance3D.new()
		head.name = "Shot_%s" % id
		head.mesh = bolts.meshes.head(id)
		head.transform = Transform3D(ProjectileView.bolt_basis(Vector3.RIGHT), prop["position"])
		var trail: MeshInstance3D = MeshInstance3D.new()
		trail.mesh = bolts.meshes.trail(id)
		var length: float = float(look["trail_length_m"])
		var radius: float = float(look["bolt_radius_m"]) * BoltMeshes.TRAIL_RADIUS_SHARE
		trail.transform = Transform3D(Basis.from_scale(Vector3(radius, length, radius)),
				Vector3(0.0, -(float(look["bolt_length_m"]) + length) * 0.5, 0.0))
		head.add_child(trail)
		bolts.add_child(head)


static func _robot_file(id: String) -> String:
	return ROBOT_DIR.path_join("%s.json" % id)


static func _prop(raw: Variant, pickup_parts: Dictionary, shot_rows: Dictionary) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "must be an object"
	var data: Dictionary = raw
	for key: Variant in data:
		if not KEYS.has(key):
			return "unknown key \"%s\"" % str(key)
	if not KINDS.has(data.get("kind")):
		return "\"kind\" must be one of %s" % [KINDS]
	var kind: String = data["kind"]
	if typeof(data.get("id")) != TYPE_STRING or String(data["id"]) == "":
		return "\"id\" must be a name"
	var id: String = data["id"]
	if kind == "robot" and not FileAccess.file_exists(_robot_file(id)):
		return "no robot data file %s" % _robot_file(id)
	if kind == "pickup" and not pickup_parts.has(id):
		return "\"%s\" is not a part of %s" % [id, SalvageView.DEFAULT_LOOK_FILE]
	if kind == "hazard" and not HAZARDS.has(id):
		return "hazard \"%s\" is not one of %s" % [id, HAZARDS.keys()]
	if kind == "reactor" and not REACTORS.has(id):
		return "reactor \"%s\" is not one of %s" % [id, REACTORS.keys()]
	if kind == "shot" and not shot_rows.has(id):
		return "\"%s\" is not a weapon row of %s" % [id, ProjectileLook.DEFAULT_FILE]
	var position: Variant = data.get("position")
	if typeof(position) != TYPE_ARRAY or (position as Array).size() != 3 \
			or not (position as Array).all(func(part: Variant) -> bool: return part is float or part is int):
		return "\"position\" must be three numbers"
	var radius: float = DEFAULT_REACTOR_RADIUS_M if kind == "reactor" else DEFAULT_RADIUS_M
	if data.has("radius"):
		if kind != "hazard" and kind != "reactor":
			return "\"radius\" is only for a hazard or a reactor"
		if not (data["radius"] is float or data["radius"] is int) or float(data["radius"]) <= 0.0:
			return "\"radius\" must be a number above 0"
		radius = float(data["radius"])
	var turn: float = 0.0
	if data.has("turn_deg"):
		if kind != "robot" and kind != "pickup":
			return "\"turn_deg\" is only for a robot or a pickup"
		if not (data["turn_deg"] is float or data["turn_deg"] is int):
			return "\"turn_deg\" must be a number"
		turn = float(data["turn_deg"])
	return {"kind": kind, "id": id, "position": Vector3(float(position[0]), float(position[1]), float(position[2])),
		"radius": radius, "turn_deg": turn}
