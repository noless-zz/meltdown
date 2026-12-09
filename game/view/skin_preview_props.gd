class_name SkinPreviewProps
extends RefCounted

## What a skin preview view places beside the skinned surfaces so SKN-2's
## "hazards, pickups and robots stay readable under every pack" can be judged
## by eye (#1816): each is drawn by the game's own view (`RobotView`,
## `SalvageView`, `ComponentView`, `SalvageRing`, `DebrisView`, `ReactorView`,
## `ProjectileView`'s bolts), so it looks exactly as it does in a run. In a
## mine view of `preview_views.json`:
##
##     "props": [{"kind": "robot" | "pickup" | "component" | "ring" | "hazard" | "reactor" | "shot" | "exit" | "miner" | "crew",
##       "id": "<name>", "position": [x, y, z], "radius": metres (hazards and reactors, optional),
##       "turn_deg": degrees (robots, pickups and components, optional)}]
##
## A robot's id is a robot data file (`data/robots/<id>.json`) and it faces
## the camera, awake and unhurt; `turn_deg` turns it that far to its left
## about its up from there (90 shows its right side, 180 its back), so a
## skin pack can be judged on every side of it (#1984). A pickup's id is a part of the salvage look
## (`view/salvage_look.json`); `turn_deg` turns it about its up from where a
## drop's spin starts (90 shows a gun's left side, -90 its right, #1986). A
## component's id is a kind of `view/component_look.json`, a heap of it as
## the game draws one, `turn_deg` turning it as a pickup's does; a ring's id
## is one of `RINGS`, the salvage ring as far from or as near to the ship as
## it gets, facing the camera (#1987). A
## shot's id is a weapon row of `view/projectile_look.json`: its head and a
## full trail, flying to the viewer's right (#1986). A hazard's id is one of `HAZARDS`, meltdown
## debris in the look it has in the game. A reactor's id is one of `REACTORS`:
## `live`, at full hull and pulsing, or `wreck`, destroyed and burning with
## its meltdown running (#1985); its pipes run to the view's walls. An
## exit's id is one of `EXITS`: the exit sign and its iris, shut or open,
## facing the camera as they face the mine (#1989). Miners and crew are
## `SkinPreviewMiners`' (#1990). Presentation only (ARC-3, MP-2): the
## states built here belong to no simulation and nothing reads them back.

const KINDS: Array[String] = ["robot", "pickup", "component", "ring", "hazard", "reactor", "shot", "exit",
		"miner", "crew"]
## The kinds that may take `turn_deg`.
const TURNED: Array[String] = ["robot", "pickup", "component", "crew"]
## Ring id to the look's brightness it glows at: out of reach, or within it.
const RINGS: Dictionary[String, String] = {"far": "far_energy", "near": "near_energy"}
const KEYS: Array[String] = ["kind", "id", "position", "radius", "turn_deg"]
const ROBOT_DIR: String = "res://data/robots"
## Hazard id to the debris entry drawn for it: a fire burning since its fall,
## a rock in its warning look, about to fall, a fallen rock, and a block (a
## slab whose side is twice the radius) fallen or about to fall (#1988).
const HAZARDS: Dictionary[String, Dictionary] = {
	"fire": {"kind": MeltdownFire.KIND_FIRE, "seconds_to_fall": 0.0, "solid": false, "box": false},
	"falling_rock": {"kind": "", "seconds_to_fall": 0.5, "solid": false, "box": false},
	"rock": {"kind": "", "seconds_to_fall": 0.0, "solid": true, "box": false},
	"block": {"kind": "", "seconds_to_fall": 0.0, "solid": true, "box": true},
	"falling_block": {"kind": "", "seconds_to_fall": 0.5, "solid": false, "box": true},
}
const DEFAULT_RADIUS_M: float = 0.8
## Reactor id to whether it is the wreck.
const REACTORS: Dictionary[String, bool] = {"live": false, "wreck": true}
const DEFAULT_REACTOR_RADIUS_M: float = 1.5
## Seconds left of the wreck's meltdown: past the urgent last half minute, so
## the light flickers as it does for most of a meltdown.
const WRECK_SECONDS_LEFT: float = 60.0
## Exit id to how far its iris stands open, 0 shut to 1 open.
const EXITS: Dictionary[String, float] = {"shut": 0.0, "open": 1.0}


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
	var heaps: Dictionary = ComponentView.parse_look(FileAccess.get_file_as_string(ComponentView.DEFAULT_LOOK_FILE))
	var known: Dictionary = {"pickup": pickups.get("parts", {}), "shot": shots.get(ProjectileLook.WEAPONS_KEY, {}),
		"component": heaps.get("kinds", {})}
	for index: int in (raw as Array).size():
		var prop: Variant = _prop(raw[index], known)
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
	## Turn in degrees to the component heaps drawn at it.
	var heaps: Dictionary[float, Array] = {}
	var rings: Array[Dictionary] = []
	var shots: Array[Dictionary] = []
	var at: Array[Vector3] = []
	var radii: Array[float] = []
	var never: Array[bool] = []
	var fallen: Array[bool] = []
	var falls: Array[float] = []
	var sizes: Array[Vector3] = []
	var kinds: Array[String] = []
	var trapped: Array[Dictionary] = []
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
			"component":
				var heap_turn: float = float(prop["turn_deg"])
				if not heaps.has(heap_turn):
					heaps[heap_turn] = []
				heaps[heap_turn].append(ComponentItem.new(String(prop["id"]), 1, position))
			"ring":
				rings.append(prop)
			"shot":
				shots.append(prop)
			"exit":
				_build_exit(prop, parent, eye)
			"miner":
				trapped.append(prop)
			"crew":
				SkinPreviewMiners.build_crew(prop, parent, eye)
			"hazard":
				var hazard: Dictionary = HAZARDS[prop["id"]]
				at.append(position)
				radii.append(float(prop["radius"]))
				never.append(false)
				fallen.append(bool(hazard["solid"]))
				falls.append(float(hazard["seconds_to_fall"]))
				sizes.append(Vector3.ONE * 2.0 * float(prop["radius"]) if hazard["box"] else Vector3.ZERO)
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
	for turn: float in heaps:
		var component_view: ComponentView = ComponentView.new()
		parent.add_child(component_view)
		component_view.spin_angle = deg_to_rad(turn)
		component_view.set_process(false)  # Held still, so each side can be judged.
		var drawn: Array[ComponentItem] = []
		drawn.assign(heaps[turn])
		component_view.draw_heaps(drawn)
	if not rings.is_empty():
		_build_rings(rings, parent, eye)
	if not shots.is_empty():
		_build_shots(shots, parent)
	if not trapped.is_empty():
		SkinPreviewMiners.build_trapped(trapped, parent, eye)
	if not at.is_empty():
		var debris_view: DebrisView = DebrisView.new()
		parent.add_child(debris_view)
		# Never held: a fire burns from its fall, a falling rock or block shows its
		# warning, a fallen one lies solid.
		debris_view.show_debris(at, radii, fallen, never, falls, sizes, kinds)
	return ""


## The exit sign and its iris at the prop, facing `eye` as they face the mine
## from the wall, the iris as open as the id says.
static func _build_exit(prop: Dictionary, parent: Node3D, eye: Vector3) -> void:
	var at: Vector3 = prop["position"]
	var facing: Basis = Basis.IDENTITY if eye.is_equal_approx(at) else Basis.looking_at(eye - at, Vector3.UP)
	var marker: ExitMarker = ExitMarker.new()
	marker.name = "Exit_%s" % prop["id"]
	parent.add_child(marker)
	marker.place(at, facing)
	var iris: ExitIris = ExitIris.new()
	marker.add_child(iris)
	iris.show_openness(EXITS[prop["id"]])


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


## Each salvage ring facing `eye`, glowing as far from or as near to the ship
## as its id says.
static func _build_rings(rings: Array[Dictionary], parent: Node3D, eye: Vector3) -> void:
	var view: SalvageRing = SalvageRing.new()
	parent.add_child(view)
	var items: Array[SalvageItem] = []
	for prop: Dictionary in rings:
		items.append(SalvageItem.new("ring", prop["position"]))
	view.show_rings(items, items, 1.0, null, null)
	for index: int in rings.size():
		var at: Vector3 = rings[index]["position"]
		var facing: Basis = Basis.IDENTITY
		if not eye.is_equal_approx(at):
			facing = Basis(Quaternion(Vector3.UP, at.direction_to(eye)))
		view.node(index).transform = Transform3D(facing, at)
		RingSkin.set_energy(view.node(index), float(view.look()[RINGS[rings[index]["id"]]]))


static func _robot_file(id: String) -> String:
	return ROBOT_DIR.path_join("%s.json" % id)


## `known` holds the ids a pickup, a shot and a component may take.
static func _prop(raw: Variant, known: Dictionary) -> Variant:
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
	if kind == "pickup" and not (known["pickup"] as Dictionary).has(id):
		return "\"%s\" is not a part of %s" % [id, SalvageView.DEFAULT_LOOK_FILE]
	if kind == "hazard" and not HAZARDS.has(id):
		return "hazard \"%s\" is not one of %s" % [id, HAZARDS.keys()]
	if kind == "reactor" and not REACTORS.has(id):
		return "reactor \"%s\" is not one of %s" % [id, REACTORS.keys()]
	if kind == "component" and not (known["component"] as Dictionary).has(id):
		return "\"%s\" is not a kind of %s" % [id, ComponentView.DEFAULT_LOOK_FILE]
	if kind == "exit" and not EXITS.has(id):
		return "exit \"%s\" is not one of %s" % [id, EXITS.keys()]
	if SkinPreviewMiners.KINDS.has(kind) and SkinPreviewMiners.check(kind, id) != "":
		return SkinPreviewMiners.check(kind, id)
	if kind == "ring" and not RINGS.has(id):
		return "ring \"%s\" is not one of %s" % [id, RINGS.keys()]
	if kind == "shot" and not (known["shot"] as Dictionary).has(id):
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
		if not TURNED.has(kind):
			return "\"turn_deg\" is only for a robot, a pickup or a component, or a crew figure"
		if not (data["turn_deg"] is float or data["turn_deg"] is int):
			return "\"turn_deg\" must be a number"
		turn = float(data["turn_deg"])
	return {"kind": kind, "id": id, "position": Vector3(float(position[0]), float(position[1]), float(position[2])),
		"radius": radius, "turn_deg": turn}
