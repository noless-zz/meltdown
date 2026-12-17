class_name BaseWalkBlocks
extends RefCounted

## What the pilot's body bumps into at the home base (#2538, part 2 of #2519;
## CRW-2, CMF-8): the plan footprint of every drawn thing that reaches into
## the body's height band, each as drawn, so the walk stops only where
## something can be seen (the owner: "only be blocked by objects").
##
## A piece standing upright (turned about the vertical only) keeps its own
## outline: a box or prism is a rectangle turned as the piece, a cylinder or
## cone a circle. A piece tipped over (a cable lying on the floor) takes the
## plan box around it, which for the quarter turns the room uses is its outline
## too. Before #2538 every piece took the plan box around it, so the cradle's
## rails, turned 35 degrees with the ship, blocked 1.5 by 1.9 m of open floor.
##
## The ship on its cradle blocks by its hull's pieces (`ShipLook`, the ship's
## own data, ARC-4) placed as `HubRoomShip.pose` places the drawn model; a
## piece lying along the ship takes the rectangle around it in the ship's
## frame. The canopy sits on the hull and needs no footprint of its own.
##
## A block stops the body's centre within `radius` of its outline. All in plan
## (x, z) of room space.

## One entry per block: {"id", "centre": Vector2, "x": Vector2, "z": Vector2,
## "half": Vector2, "round": bool}; `x` and `z` are the outline's unit axes in
## plan and `half` its half sizes along them; a round block's radius is `half.x`.
var blocks: Array[Dictionary] = []
var radius: float = 0.0


func _init(p_radius: float) -> void:
	radius = p_radius


## Adds the room piece `piece` (`HubRoomSpec`'s props and details) when it
## reaches into `band` (room-space heights, min and max).
func add_piece(piece: Dictionary, band: Vector2) -> void:
	var size: Vector3 = piece["size"]
	var placed: Transform3D = HubRoomDetails.placed(piece)
	var shape: String = str(piece["shape"])
	_add(str(piece["id"]), placed, AABB(-size * 0.5, size), shape == "cylinder" or shape == "cone", band)


## Adds every hull piece of `look` (`ShipLook.look`) for the ship `ship`
## (`HubRoomShip.parse`'s) as `<prefix><index>`.
func add_ship(ship: Dictionary, look: Dictionary, band: Vector2, prefix: String = "ship_hull_") -> void:
	var pose: Transform3D = HubRoomShip.pose(ship)
	var pieces: Array = look.get("pieces", [])
	for i: int in pieces.size():
		var piece: Dictionary = pieces[i]
		var turn: Vector3 = (piece["turn"] as Vector3) * (PI / 180.0)
		var local: Transform3D = Transform3D(Basis.from_euler(turn) * Basis.from_scale(piece["size"]), piece["offset"])
		# Ship pieces are unit shapes two metres across (`RobotMeshes`), sized by scale.
		var box: AABB = local * AABB(-Vector3.ONE, Vector3.ONE * 2.0)
		_add("%s%d" % [prefix, i], pose, box, false, band)


## Adds a square of half size `half` about `centre`, square to the room (a station's console).
func add_square(id: String, centre: Vector2, half: float) -> void:
	blocks.append({"id": id, "centre": centre, "x": Vector2.RIGHT, "z": Vector2.DOWN, "half": Vector2.ONE * half,
		"round": false})


## The index of the first block that stops a body centred at `at`, or -1.
func refusing(at: Vector2) -> int:
	for i: int in blocks.size():
		if distance(i, at) < radius:
			return i
	return -1


## How far `at` lies from block `index`'s outline; 0 inside it.
func distance(index: int, at: Vector2) -> float:
	var block: Dictionary = blocks[index]
	var off: Vector2 = at - (block["centre"] as Vector2)
	var half: Vector2 = block["half"]
	if block["round"]:
		return maxf(0.0, off.length() - half.x)
	var local: Vector2 = Vector2(off.dot(block["x"]), off.dot(block["z"]))
	return (local - local.clamp(-half, half)).length()


## The ids of every block, in order.
func ids() -> Array[String]:
	var found: Array[String] = []
	for block: Dictionary in blocks:
		found.append(block["id"])
	return found


## `box` in the space of `frame`, blocking when it reaches into `band`.
func _add(id: String, frame: Transform3D, box: AABB, round: bool, band: Vector2) -> void:
	var room_box: AABB = frame * box
	if room_box.end.y <= band.x or room_box.position.y >= band.y:
		return
	var basis: Basis = frame.basis
	if not basis.y.normalized().is_equal_approx(Vector3.UP):
		var plan: Vector2 = Vector2(room_box.size.x, room_box.size.z) * 0.5
		blocks.append({"id": id, "centre": Vector2(room_box.get_center().x, room_box.get_center().z),
			"x": Vector2.RIGHT, "z": Vector2.DOWN, "half": plan, "round": false})
		return
	var x_axis: Vector2 = Vector2(basis.x.x, basis.x.z)
	var z_axis: Vector2 = Vector2(basis.z.x, basis.z.z)
	var centre: Vector3 = frame * box.get_center()
	var half: Vector2 = Vector2(box.size.x * x_axis.length(), box.size.z * z_axis.length()) * 0.5
	if round:
		half = Vector2.ONE * maxf(half.x, half.y)
	blocks.append({"id": id, "centre": Vector2(centre.x, centre.z), "x": x_axis.normalized(),
		"z": z_axis.normalized(), "half": half, "round": round})
