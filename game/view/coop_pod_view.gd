class_name CoopPodView
extends Node3D

## Draws co-op escape pods, the line from a towing ship to its pod, and the
## level's repair point (#2392, COOP-3, MP-2). A pod is a blinking blue
## capsule where the ship was lost; a tow is a straight line from the towing
## ship to the pod it pulls; the repair point is a ring the size of the
## pods' `repair_reach`, turned to face the player, with a word above it. In a
## one-ship run, or with pods off, nothing shows.
##
## Which pods there are and who tows them come from the agreed game in co-op, so
## no pod shows on a wrong guess (#3023, decision record 0021). The ships are drawn
## ahead of that game, so a towed pod keeps the place it has beside the ship that
## tows it, moved and turned to where that ship is drawn.
##
## It only reads the sim it is given and never writes to it. Pods are matched by
## their owner's index, never by object, because a sim may be a fresh copy every
## tick; each ship leaves at most one pod per level, so the index is enough. A
## pod's drawn place eases toward its true one, so a 60 Hz tow does not
## judder at the headset's rate. The look is `res://view/coop_pod_look.json`
## (`CoopPodLook`, ARC-4).

const NODE_NAME: String = "CoopPodView"
## How quickly a drawn pod catches up with its simulated place, per second.
const EASE_PER_SECOND: float = 20.0
## The repair word sits this far above the ring, as a share of the ring's radius.
const LABEL_ABOVE: float = 1.3
const LABEL_FONT_SIZE: int = 64

var _look: Dictionary = CoopPodLook.FALLBACK
var _pod_mesh: CapsuleMesh = null
var _pod_material: StandardMaterial3D = null
var _tow_mesh: CylinderMesh = null
var _tow_material: StandardMaterial3D = null
## Per pod owner: [pod node, tow node].
var _pods: Dictionary[int, Array] = {}
var _repair: MeshInstance3D = null
var _repair_reach: float = -1.0
var _label: Label3D = null
var _time: float = 0.0
## What has been drawn so far, for the m5 coop_pods acceptance check.
var most_pods_shown: int = 0
var tow_was_shown: bool = false
var repair_was_shown: bool = false


func _init(look: Dictionary = CoopPodLook.load_file()) -> void:
	name = NODE_NAME
	_look = look
	_pod_material = _glow(_look["pod_color"])
	_pod_mesh = CapsuleMesh.new()
	_pod_mesh.radius = _look["pod_radius_m"]
	_pod_mesh.height = maxf(_look["pod_length_m"], 2.0 * float(_look["pod_radius_m"]))
	_tow_material = _glow(_look["tow_color"])
	_tow_mesh = CylinderMesh.new()
	_tow_mesh.top_radius = float(_look["tow_width_m"]) * 0.5
	_tow_mesh.bottom_radius = _tow_mesh.top_radius
	_tow_mesh.height = 1.0
	_tow_mesh.radial_segments = 6
	_tow_mesh.rings = 1
	_repair = MeshInstance3D.new()
	_repair.name = "RepairPoint"
	_repair.material_override = _glow(_look["repair_color"])
	_repair.visible = false
	add_child(_repair)
	_label = Label3D.new()
	_label.name = "RepairLabel"
	_label.text = _look["repair_text"]
	_label.font_size = LABEL_FONT_SIZE
	_label.pixel_size = float(_look["repair_text_height_m"]) / LABEL_FONT_SIZE
	_label.modulate = _look["repair_color"]
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	_label.visible = false
	add_child(_label)


## Shows `sim`'s pods, tows and repair point as seen from ship `own`; `delta`
## eases the pods and blinks them. In co-op `sim` is the agreed game and
## `drawn` each ship's pose as this frame draws it, by ship number; without it the
## ships are where `sim` has them.
func show_pods(sim: Sim, own: int, delta: float, drawn: Array[Transform3D] = []) -> void:
	_time += delta
	var on: bool = sim != null and sim.pods != null and sim.ships.size() >= 2
	var live: Dictionary[int, bool] = {}
	if on:
		var energy: float = float(_look["glow_energy"]) * (0.65 + 0.35 * sin(TAU * float(_look["blink_hz"]) * _time))
		_pod_material.emission_energy_multiplier = energy
		for pod: EscapePod in sim.pods.pods:
			live[pod.owner] = true
			_show_pod(sim, pod, delta, drawn)
	for index: int in _pods.keys():
		if not live.has(index):
			for node: Node3D in _pods[index]:
				remove_child(node)
				node.queue_free()
			_pods.erase(index)
	_show_repair(sim if on else null, own, drawn)
	most_pods_shown = maxi(most_pods_shown, shown_pods())
	tow_was_shown = tow_was_shown or tows_shown() > 0
	repair_was_shown = repair_was_shown or repair_shown()


## Pods drawn now.
func shown_pods() -> int:
	return _pods.size()


## Tow lines drawn now.
func tows_shown() -> int:
	var count: int = 0
	for nodes: Array in _pods.values():
		count += 1 if (nodes[1] as Node3D).visible else 0
	return count


func repair_shown() -> bool:
	return _repair.visible


## Where the pod of ship `index` is drawn, or `Vector3.INF` when it is not.
func pod_position(index: int) -> Vector3:
	return (_pods[index][0] as Node3D).position if _pods.has(index) else Vector3.INF


## Where ship `index` is drawn: its pose in `drawn`, or the one `sim` holds.
static func _ship_pose(sim: Sim, index: int, drawn: Array[Transform3D]) -> Transform3D:
	if index < drawn.size():
		return drawn[index]
	return Transform3D(sim.ships[index].orientation, sim.ships[index].position)


## The place of `pod`, one of `sim`'s, towed by a ship drawn at `tower`: as far
## from it and on the same side of it as in `sim`.
static func _towed_place(sim: Sim, pod: EscapePod, tower: Transform3D) -> Vector3:
	var ship: ShipState = sim.ships[pod.towed_by]
	return tower.origin + tower.basis * (ship.orientation.inverse() * (pod.position - ship.position))


func _show_pod(sim: Sim, pod: EscapePod, delta: float, drawn: Array[Transform3D]) -> void:
	var towed: bool = pod.towed_by >= 0 and pod.towed_by < sim.ships.size()
	var tower: Transform3D = _ship_pose(sim, pod.towed_by, drawn) if towed else Transform3D.IDENTITY
	var place: Vector3 = _towed_place(sim, pod, tower) if towed else pod.position
	if not _pods.has(pod.owner):
		var body: MeshInstance3D = MeshInstance3D.new()
		body.name = "Pod%d" % pod.owner
		body.mesh = _pod_mesh
		body.material_override = _pod_material
		body.position = place
		var tow: MeshInstance3D = MeshInstance3D.new()
		tow.name = "Tow%d" % pod.owner
		tow.mesh = _tow_mesh
		tow.material_override = _tow_material
		add_child(body)
		add_child(tow)
		_pods[pod.owner] = [body, tow]
	var nodes: Array = _pods[pod.owner]
	var body_node: Node3D = nodes[0]
	var catch_up: float = 1.0 - exp(-EASE_PER_SECOND * delta) if delta > 0.0 else 1.0
	body_node.position = body_node.position.lerp(place, catch_up)
	var tow_node: Node3D = nodes[1]
	tow_node.visible = towed
	if towed:
		_span(tow_node, tower.origin, body_node.position)


## Stretches the unit cylinder `node` from `from` to `to`.
static func _span(node: Node3D, from: Vector3, to: Vector3) -> void:
	var along: Vector3 = to - from
	var length: float = along.length()
	if length < 0.001:
		node.visible = false
		return
	var turn: Basis = Basis(Quaternion(Vector3.UP, along / length))
	node.transform = Transform3D(turn * Basis.from_scale(Vector3(1.0, length, 1.0)), (from + to) * 0.5)


func _show_repair(sim: Sim, own: int, drawn: Array[Transform3D]) -> void:
	var point: Vector3 = sim.pods.repair_point if sim != null else Vector3.INF
	var shown: bool = point.is_finite()
	_repair.visible = shown
	_label.visible = shown
	if not shown:
		return
	var reach: float = sim.pods.rules.repair_reach
	if reach != _repair_reach:
		_repair_reach = reach
		var ring: TorusMesh = TorusMesh.new()
		var half: float = float(_look["repair_ring_thickness_m"]) * 0.5
		ring.inner_radius = maxf(reach - half, 0.01)
		ring.outer_radius = reach + half
		ring.rings = 48
		_repair.mesh = ring
	var viewer: Vector3 = _ship_pose(sim, own, drawn).origin if own >= 0 and own < sim.ships.size() \
			else point + Vector3.BACK
	var facing: Vector3 = viewer - point
	# A torus lies in the XZ plane; turn its axis (Y) toward the viewer so it reads as a ring.
	var turn: Basis = Basis(Quaternion(Vector3.UP, facing.normalized())) if facing.length() > 0.01 else Basis.IDENTITY
	_repair.transform = Transform3D(turn, point)
	_label.position = point + _up_of(turn) * reach * LABEL_ABOVE


## The ring's own up: perpendicular to its axis, toward world up where it can.
static func _up_of(turn: Basis) -> Vector3:
	var axis: Vector3 = turn.y
	var up: Vector3 = Vector3.UP - axis * axis.dot(Vector3.UP)
	return up.normalized() if up.length() > 0.01 else turn.z


static func _glow(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	return material
