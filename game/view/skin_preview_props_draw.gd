class_name SkinPreviewPropsDraw
extends RefCounted

## How a skin preview view draws its exits, shots and salvage rings (#1986,
## #1987, #1989), each as the game's own view draws it. Split from
## `SkinPreviewProps` to keep that file short (#2068); `SkinPreviewProps`
## extends this class, so `SkinPreviewProps.RINGS`, `SkinPreviewProps.EXITS`
## and the builders keep their names. Presentation only (ARC-3, MP-2): nothing
## here belongs to a simulation.

## Ring id to the look's brightness it glows at: out of reach, or within it.
const RINGS: Dictionary[String, String] = {"far": "far_energy", "near": "near_energy"}
## Exit id to how far its iris stands open, 0 shut to 1 open.
const EXITS: Dictionary[String, float] = {"shut": 0.0, "open": 1.0}


## The exit sign, its iris and the hangar behind it (#2658) at the prop, facing `eye` as they face the mine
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
	marker.add_child(ExitIrisHangar.new())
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
