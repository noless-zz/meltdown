extends RefCounted

## The footprints the base walk bumps into (#2538, CRW-2, CMF-8): a piece
## blocks by its own outline as drawn, turned as it stands, a round post by a
## circle, the ship by its hull; nothing over or under the body's band blocks.

const RADIUS: float = 0.15
const BAND: Vector2 = Vector2(-1.1, 0.7)


static func _piece(id: String, shape: String, size: Vector3, position: Vector3, yaw_deg: float) -> Dictionary:
	return {"id": id, "shape": shape, "size": size, "position": position, "rotation": Vector3(0.0, yaw_deg, 0.0)}


func test_a_turned_rail_blocks_along_its_length_but_not_the_floor_beside_it() -> String:
	var blocks: BaseWalkBlocks = BaseWalkBlocks.new(RADIUS)
	blocks.add_piece(_piece("rail", "box", Vector3(0.25, 0.5, 1.8), Vector3(0.0, -0.95, 0.0), 35.0), BAND)
	var along: Vector2 = Vector2(sin(deg_to_rad(35.0)), cos(deg_to_rad(35.0)))  # The rail's own z in plan.
	var across: Vector2 = Vector2(along.y, -along.x)
	for at: Vector2 in [along * 0.85, -along * 0.85, across * (0.125 + RADIUS - 0.01)]:
		if blocks.refusing(at) < 0:
			return "a body at %s overlaps the rail but is let through" % at
	# Inside the plan box around the turned rail, yet well clear of the rail itself.
	for at: Vector2 in [across * (0.125 + RADIUS + 0.02), Vector2(0.55, -0.55), Vector2(-0.55, 0.55)]:
		if blocks.refusing(at) >= 0:
			return "the floor at %s, %.2f m from the rail, is refused" % [at, blocks.distance(0, at)]
	return ""


func test_a_round_post_blocks_by_its_circle() -> String:
	var blocks: BaseWalkBlocks = BaseWalkBlocks.new(RADIUS)
	blocks.add_piece(_piece("post", "cylinder", Vector3(0.9, 0.7, 0.9), Vector3(2.0, -0.85, 1.0), 0.0), BAND)
	var centre: Vector2 = Vector2(2.0, 1.0)
	if blocks.refusing(centre + Vector2(0.45 + RADIUS - 0.01, 0.0)) < 0:
		return "a body touching the post's side is let through"
	var corner: Vector2 = centre + Vector2(0.45, 0.45)  # The plan square's corner, 0.19 m off the circle.
	if blocks.refusing(corner) >= 0:
		return "the corner of the square round the post is refused, %.2f m from it" % blocks.distance(0, corner)
	return ""


func test_a_tipped_piece_blocks_by_the_box_round_it() -> String:
	var blocks: BaseWalkBlocks = BaseWalkBlocks.new(RADIUS)
	var cable: Dictionary = _piece("cable", "cylinder", Vector3(0.05, 2.1, 0.05), Vector3(0.0, -1.0, 0.0), 0.0)
	cable["rotation"] = Vector3(0.0, 0.0, 90.0)  # Lying along x.
	blocks.add_piece(cable, BAND)
	if blocks.refusing(Vector2(1.0, 0.0)) < 0 or blocks.refusing(Vector2(0.0, 0.0)) < 0:
		return "the lying cable is stepped through"
	if blocks.refusing(Vector2(0.0, 0.025 + RADIUS + 0.01)) >= 0:
		return "the floor beside the lying cable is refused"
	return ""


func test_pieces_over_or_under_the_band_never_block() -> String:
	var blocks: BaseWalkBlocks = BaseWalkBlocks.new(RADIUS)
	blocks.add_piece(_piece("marking", "box", Vector3(1.0, 0.01, 1.0), Vector3(0.0, -1.195, 0.0), 0.0), BAND)
	blocks.add_piece(_piece("beam", "box", Vector3(1.0, 0.2, 1.0), Vector3(0.0, 1.5, 0.0), 0.0), BAND)
	return "" if blocks.blocks.is_empty() else "blocks %s" % blocks.ids()


func test_the_shipped_ship_blocks_by_its_hull_under_its_middle_and_its_wingtips() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var look: ShipLook = ShipLook.load_file()
	var blocks: BaseWalkBlocks = BaseWalkBlocks.new(RADIUS)
	blocks.add_ship(spec.ship, look.look, Vector2(-spec.eye_height + 0.1, -spec.eye_height + 1.9))
	if blocks.blocks.size() < 3:
		return "the ship has %d blocks" % blocks.blocks.size()
	var pose: Transform3D = HubRoomShip.pose(spec.ship)
	for local: Vector3 in [Vector3(0.0, -0.08, 0.15), Vector3(0.95, -0.08, 0.2), Vector3(-0.95, -0.08, 0.2)]:
		var at: Vector3 = pose * local
		if blocks.refusing(Vector2(at.x, at.z)) < 0:
			return "the hull at ship point %s is walked through" % local
	for id: String in blocks.ids():
		if not id.begins_with("ship_hull_"):
			return "a ship block is called %s" % id
	return ""
