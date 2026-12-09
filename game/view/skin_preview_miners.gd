class_name SkinPreviewMiners
extends RefCounted

## The miners a skin preview view places (#1990, part 3g of #1945; SKN-1,
## SKN-2, SLV-3, CRW-1), drawn by the game's own code so a pack is judged on
## them as they look in a run: a prop of kind `miner` (id `trapped`) is a
## trapped miner as `MinerView` draws it, its beacon, ring, pod and the label
## that names it, as first seen from the camera; a prop of kind `crew` (id a
## role of `view/hub_tavern_crowd.json`) is one crew figure of the tavern,
## standing in its role's colour, made with `HubTavernFigureMesh`'s mesh and
## material. A crew figure faces the camera; `turn_deg` turns it that far to
## its left about its up from there. Presentation only (ARC-3, MP-2): the
## rescue state built here belongs to no simulation and nothing reads it back.

const KINDS: Array[String] = ["miner", "crew"]
const MINER_IDS: Array[String] = ["trapped"]


## "" when `id` names something of `kind`, else the reason.
static func check(kind: String, id: String) -> String:
	if kind == "miner" and not MINER_IDS.has(id):
		return "miner \"%s\" is not one of %s" % [id, MINER_IDS]
	if kind == "crew" and not HubTavernCrowdSpec.load_shipped().roles.has(id):
		return "\"%s\" is not a role of %s" % [id, HubTavernCrowdSpec.DEFAULT_FILE]
	return ""


## Draws the trapped miners of `props` under `parent` in one `MinerView`, each
## labelled as first seen from `eye`.
static func build_trapped(props: Array[Dictionary], parent: Node3D, eye: Vector3) -> void:
	var rescue: MinerRescue = MinerRescue.new()
	for prop: Dictionary in props:
		var at: Vector3 = prop["position"]
		rescue.trapped.append(Vector3i((at * float(RobotSpawn.SCALE)).round()))
		rescue.held.append(0)
	var ship: ShipState = ShipState.new()
	ship.position = eye
	var view: MinerView = MinerView.new()
	parent.add_child(view)
	view.show_miners(rescue, ship)


## One crew figure of `prop`'s role, standing at the prop and facing `eye`.
static func build_crew(prop: Dictionary, parent: Node3D, eye: Vector3) -> MultiMeshInstance3D:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var at: Vector3 = prop["position"]
	var level: Vector3 = Vector3(eye.x - at.x, 0.0, eye.z - at.z)
	var facing: Basis = Basis.IDENTITY if level.is_zero_approx() else Basis.looking_at(level, Vector3.UP)
	facing = facing * Basis(Vector3.UP, deg_to_rad(float(prop["turn_deg"])))
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = HubTavernFigureMesh.build(spec)
	many.instance_count = 1
	many.set_instance_transform(0, Transform3D.IDENTITY)
	many.set_instance_custom_data(0, Color(spec.role_color(String(prop["id"])), 0.0))
	var figure: MultiMeshInstance3D = MultiMeshInstance3D.new()
	figure.name = "Crew_%s" % prop["id"]
	figure.multimesh = many
	figure.material_override = HubTavernFigureMesh.material(spec)
	figure.transform = Transform3D(facing, at)
	parent.add_child(figure)
	return figure
