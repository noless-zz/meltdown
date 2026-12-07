class_name AcceptanceWarmSamples
extends RefCounted

## One of each thing a flight can show that is only built when it first
## appears (#1953, PRF-1): every weapon's bolt head and trail, the muzzle,
## impact and hit flashes, the wall and hit sparks, a robot of every data
## file, every salvage look and a pickup mark. Each is made by its own view
## class through the calls the flight makes, so `MaterialWarm` meets the very
## materials and meshes the flight will draw. The robots' death bursts and
## debris are not here yet: they need simulation events to build.
##
## A tree of view nodes, never added to the scene; whoever asks frees it.

const ROBOTS_DIR: String = "res://data/robots"
## The groups made, in order: `build` gives its root one child per name.
const GROUPS: Array[String] = ["bolts", "flashes_and_sparks", "robots", "salvage", "pickup_marks"]


## A root with one child per name in `GROUPS`.
static func build() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "WarmSamples"
	for group: String in GROUPS:
		var made: Node3D = _group(group)
		made.name = group
		root.add_child(made)
	return root


static func _group(group: String) -> Node3D:
	match group:
		"bolts":
			return _bolts()
		"flashes_and_sparks":
			return _flashes_and_sparks()
		"robots":
			return _robots()
		"salvage":
			return _salvage()
	var marks: PickupMarks = PickupMarks.new()
	marks.start(Vector3.ZERO, Color.WHITE)
	return marks


## A head and a trail for the default bolt and every weapon row.
static func _bolts() -> Node3D:
	var view: ProjectileView = ProjectileView.new()
	var holder: Node3D = Node3D.new()
	var weapons: Array = [""]
	weapons.append_array(view.weapon_rows().keys())
	for weapon: Variant in weapons:
		for mesh: Mesh in [view.meshes.head(str(weapon)), view.meshes.trail(str(weapon))]:
			var drawn: MeshInstance3D = MeshInstance3D.new()
			drawn.mesh = mesh
			holder.add_child(drawn)
	view.free()
	return holder


static func _flashes_and_sparks() -> Node3D:
	var view: ProjectileView = ProjectileView.new()
	view.muzzle_flashes.flash(Vector3.ZERO)
	view.impact_flashes.flash(Vector3.ZERO)
	for kind: int in BoltImpacts.Kind.values():
		view.impacts.strike(kind, Vector3.ZERO, Vector3.UP, Color.WHITE)
	return view


static func _robots() -> Node3D:
	var view: RobotView = RobotView.new()
	var robots: Array[RobotState] = []
	for file: String in DirAccess.get_files_at(ROBOTS_DIR):
		if not file.ends_with(".json"):
			continue
		var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string("%s/%s" % [ROBOTS_DIR, file]))
		if def != null and def.error == "":
			robots.append(RobotState.new(def))
	view.show_robots(robots, robots, 1.0)
	return view


static func _salvage() -> Node3D:
	var view: SalvageView = SalvageView.new()
	var items: Array[SalvageItem] = []
	for id: String in view.looked_ids():
		items.append(SalvageItem.new(id))
	view.show_salvage(items, items, 1.0)
	return view
