extends RefCounted

## Pointing at the Workbench tree, frame by frame through the real
## `HubStations` (#1710, CRW-2, PLT-5, ARC-3, ARC-4). The owner: "it's too
## jittery, it's sliding left and right, and it's hard to stay on a certain,
## especially the middle values of the shield or the armor, the hull". A ray
## wobbling by the template's `point_wobble_deg` round the middle shield node
## or the middle hull node for 2 s never changes the selection, and the ray's
## dot stays on it; a deliberate move to the neighbouring node takes it within
## the dwell; and the tree does not scroll under the ray when the aim selects.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bench: GDScript = preload("res://tests/test_hub_craft_moment.gd")
const FRAME: float = 1.0 / 72.0
const WOBBLE_SECONDS: float = 2.0
## Slow drift, a hand's sway and tremor.
const WOBBLE_HZ: Array[float] = [0.5, 2.0, 7.0]
## The aim comes from the seat, as the template's target sizes are measured.
const SEAT: Vector3 = Vector3.ZERO


## The bench open with the middle node of `kind`'s upgrades (by place along
## the tree) selected by the stick, so the window shows it: [hub, stations, id].
static func _on_the_middle(kind: String) -> Array:
	var opened: Array = Bench._at_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var placed: Dictionary[String, Vector2] = HubCraftTree.positions(hub.model)
	var of_kind: Array[String] = []
	for id: String in HubCraftTree.order(hub.model):
		if hub.model.tree.get_upgrade(id).kind == kind:
			of_kind.append(id)
	of_kind.sort_custom(func(a: String, b: String) -> bool: return placed[a].x < placed[b].x)
	var middle: String = of_kind[of_kind.size() / 2] if not of_kind.is_empty() else ""
	stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	HubStationSelect.point_at(stations, middle)  # Its branch's page by the stick, then the aim (#1771).
	stations.advance(HubStations.SETTLE_SECONDS)
	return [hub, stations, middle if view.selected_node == middle else ""]


static func _place(stations: HubStations, id: String) -> Vector3:
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	return HubScreenMeasure.in_space_of(view.nodes[id], stations.get_parent()).origin


## `along` turned by `degrees` towards `angle` (radians round the aim).
static func _tilted(along: Vector3, degrees: float, angle: float) -> Vector3:
	var right: Vector3 = along.cross(Vector3.UP).normalized()
	var up: Vector3 = right.cross(along).normalized()
	var axis: Vector3 = (up * cos(angle) - right * sin(angle)).normalized()
	return along.rotated(axis, deg_to_rad(degrees))


## The drawn node nearest node `id` on the face, other than it.
static func _neighbour(stations: HubStations, id: String) -> String:
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var best: String = ""
	for other: String in view.nodes:
		if other != id and (best == "" or view.nodes[other].position.distance_to(view.nodes[id].position)
				< view.nodes[best].position.distance_to(view.nodes[id].position)):
			best = other
	return best


## One frame with the hand pointing along `along` from the seat.
static func _frame(stations: HubStations, along: Vector3) -> void:
	stations.advance(FRAME)
	stations.point(SEAT, along)


static func _wobble_problem(kind: String) -> String:
	var opened: Array = _on_the_middle(kind)
	var stations: HubStations = opened[1]
	var id: String = opened[2]
	if id == "":
		Stations._free(stations)
		return "the stick never selected the middle %s node" % kind
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var room: HubRoom = stations.get_parent() as HubRoom
	var wobble: float = HubStationTemplate.load_file()["point_wobble_deg"]
	var problem: String = ""
	for hz: float in WOBBLE_HZ:
		var centre: Vector3 = (_place(stations, id) - SEAT).normalized()
		for frame: int in int(WOBBLE_SECONDS / FRAME):
			var turn: float = TAU * hz * frame * FRAME
			var along: Vector3 = _tilted(centre, wobble * sin(turn * 0.5 + 1.0), turn)  # Round and across the node.
			_frame(stations, along)
			var hit: Variant = AimTargets.slot_hit(stations, room, SEAT, along)
			if view.selected_node != id:
				problem = "a %.1f° wobble at %.1f Hz round the middle %s node %s moved the selection to %s after %.2f s" \
					% [wobble, hz, kind, id, view.selected_node, frame * FRAME]
			elif hit is Vector3 and (hit as Vector3).distance_to(AimTargets.on_ray(SEAT, along, _place(stations, id))) > 0.0005:
				problem = "a %.1f° wobble at %.1f Hz round %s put the ray's dot on another node" % [wobble, hz, id]
			if problem != "":
				break
		if problem != "":
			break
	Stations._free(stations)
	return problem


func test_a_wobble_round_the_middle_shield_node_keeps_it() -> String:
	return _wobble_problem("shield")


func test_a_wobble_round_the_middle_hull_node_keeps_it() -> String:
	return _wobble_problem("hull")


func test_a_move_to_the_neighbour_takes_it_within_the_dwell() -> String:
	var problem: String = ""
	for kind: String in ["shield", "hull"]:
		var opened: Array = _on_the_middle(kind)
		var stations: HubStations = opened[1]
		var id: String = opened[2]
		var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
		var dwell: float = HubStationTemplate.load_file()["point_dwell_s"]
		if id == "":
			problem = "the stick never selected the middle %s node" % kind
		else:
			for frame: int in 10:
				_frame(stations, _place(stations, id) - SEAT)
			var next: String = _neighbour(stations, id)
			var seconds: float = 0.0
			while view.selected_node != next and seconds <= dwell:
				_frame(stations, _place(stations, next) - SEAT)
				seconds += FRAME
			if view.selected_node != next:
				problem = "pointing from %s to its neighbour %s left %s selected after %.2f s" % [id, next, view.selected_node, seconds]
		Stations._free(stations)
		if problem != "":
			break
	return problem


func test_selecting_by_pointing_does_not_scroll_the_tree() -> String:
	var opened: Array = _on_the_middle("shield")
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var id: String = opened[2]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var problem: String = "the stick never selected the middle shield node" if id == "" else ""
	var before: Dictionary[String, Vector3] = {}
	for each: String in view.nodes:
		before[each] = _place(stations, each)
	for each: String in before:
		if problem != "":
			break
		for frame: int in 3:
			_frame(stations, before[each] - SEAT)
		if view.selected_node != each:
			problem = "pointing at %s selected %s" % [each, view.selected_node]
		for other: String in before:
			if view.nodes.has(other) and _place(stations, other).distance_to(before[other]) > 0.0005:
				problem = "selecting %s by pointing moved %s on the screen" % [each, other]
				break
	if problem == "":  # A page flip scrolls the tree to the next branch as a whole (#1771).
		Stations._tap(stations, DevMenuModel.RIGHT)
		stations.advance(HubStations.SETTLE_SECONDS)
		var chosen: String = view.selected_node
		var branch: String = HubCraftTree.BRANCH_PREFIX + hub.model.tree.get_upgrade(chosen).branch if chosen != "" else ""
		var follows: float = HubCraftTree.on_face(hub.model, branch)[chosen].x if chosen != "" else 0.0
		if chosen == "" or absf(view.nodes[chosen].position.x - follows) > 0.0005:
			problem = "after pointing, a page flip to %s did not scroll the tree to its branch" % chosen
	Stations._free(stations)
	return problem
