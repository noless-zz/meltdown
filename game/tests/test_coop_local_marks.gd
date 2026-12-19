extends RefCounted

## A joiner sees its own pickups and rescues, not the host's (#2698, MP-1,
## MP-2): the view takes the local ship's index from the session, so on a
## joiner's headset (ship 1) its own taken heap leaves a mark and its own
## rescued miner rises into its ship, while the host's (ship 0) do not.


func test_a_joiner_marks_its_own_pickup_and_not_the_hosts() -> String:
	var view: ComponentView = ComponentView.new()
	var hosts: SimEvent = SimEvent.new(SimEvent.Kind.COMPONENT_COLLECTED, 0, 0.0, Vector3(1, 0, -4))
	hosts.component = "cell_salts"
	var own: SimEvent = SimEvent.new(SimEvent.Kind.COMPONENT_COLLECTED, 1, 0.0, Vector3(3, 0, -4))
	own.component = "cell_salts"
	view.feed([hosts] as Array[SimEvent], 1)
	var after_hosts: int = view.marks.started_count
	view.feed([own] as Array[SimEvent], 1)
	var after_own: int = view.marks.started_count
	view.free()
	if after_hosts != 0:
		return "the host's pickup started %d marks on the joiner's headset" % after_hosts
	if after_own != 1:
		return "the joiner's own pickup started %d marks" % after_own
	return ""


func test_a_joiners_own_rescue_rises_into_its_ship() -> String:
	var leave: MinerLeave = MinerLeave.new()
	leave.configure({}, BoxMesh.new(), MinerPod.new())
	var at: Vector3 = Vector3(3, 0, -4)
	var event: SimEvent = SimEvent.new(SimEvent.Kind.MINER_RESCUED, 1, 0.0, at)
	leave.feed([event] as Array[SimEvent], [] as Array[Node3D], 1)
	var ship: ShipState = ShipState.new()
	ship.position = Vector3(-10, 0, 0)
	leave.advance(float(MinerLeave.FALLBACK["seconds"]) * 0.99, ship)
	leave.advance(0.0, ship)
	var moved: Vector3 = leave.copy(0).position - at
	leave.free()
	if moved.x >= 0.0:
		return "the joiner's own rescued miner did not rise towards its ship: moved %s" % moved
	return ""


func test_a_hosts_rescue_rises_straight_up_on_the_joiners_headset() -> String:
	var leave: MinerLeave = MinerLeave.new()
	leave.configure({}, BoxMesh.new(), MinerPod.new())
	var at: Vector3 = Vector3(3, 0, -4)
	var event: SimEvent = SimEvent.new(SimEvent.Kind.MINER_RESCUED, 0, 0.0, at)
	leave.feed([event] as Array[SimEvent], [] as Array[Node3D], 1)
	var ship: ShipState = ShipState.new()
	ship.position = Vector3(-10, 0, 0)
	leave.advance(float(MinerLeave.FALLBACK["seconds"]) * 0.99, ship)
	leave.advance(0.0, ship)
	var moved: Vector3 = leave.copy(0).position - at
	leave.free()
	if moved.x != 0.0 or moved.z != 0.0 or moved.y <= 0.0:
		return "the host's rescued miner moved %s on the joiner's headset" % moved
	return ""
