extends RefCounted

## Where the placed checklist board stands (#2229, DEV-6, CMF-8, ARC-3, ARC-4),
## no scene: a drag keeps it within the board file's distances, upright and
## facing the head; pinned at the base its offset from the pilot is kept across
## a walk and a hop; pinned in the cockpit it keeps its cockpit pose; unpinned
## at the base it keeps its place in the room.

const NEAR: float = 0.5
const FAR: float = 1.5
## The rig's head: standing, looking along -z.
const HEAD: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))


static func place() -> ChecklistBoardPlace:
	return ChecklistBoardPlace.new(NEAR, FAR)


## The room's transform under the rig for the pilot's eye at `eye` (room
## space), as `HubHop.hang` sets it with the head at `HEAD`.
static func room_for(eye: Transform3D) -> Transform3D:
	return HEAD * eye.affine_inverse()


## The board at `pose` (rig space) as seen from the pilot's eye: room space,
## then the eye's space.
static func from_pilot(pose: Transform3D, room: Transform3D, eye: Transform3D) -> Transform3D:
	return eye.affine_inverse() * room.affine_inverse() * pose


static func near(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < 0.0001 and a.basis.x.distance_to(b.basis.x) < 0.0001 \
		and a.basis.y.distance_to(b.basis.y) < 0.0001


## A drag by an aim from the head towards `towards` (rig space), the board grabbed in its middle.
static func dragged(towards: Vector3) -> Transform3D:
	var placing: ChecklistBoardPlace = place()
	var board: Transform3D = Transform3D(Basis.IDENTITY, HEAD.origin + Vector3(0.0, 0.0, -0.9))
	var aim: Transform3D = Transform3D(Basis.IDENTITY, HEAD.origin)
	placing.grab(aim, board, board.origin)
	return placing.drag(Transform3D(Basis.IDENTITY, HEAD.origin).looking_at(towards), HEAD)


func test_a_drag_moves_the_board_and_keeps_it_within_the_limits() -> String:
	var aside: Transform3D = dragged(HEAD.origin + Vector3(1.0, -0.2, -1.0))
	var away: float = aside.origin.distance_to(HEAD.origin)
	if absf(away - 0.9) > 0.001 or aside.origin.x < 0.4:
		return "dragged aside to %s, %.3f m away" % [aside.origin, away]
	var board: Transform3D = Transform3D(Basis.IDENTITY, HEAD.origin + Vector3(0.0, 0.0, -0.9))
	var from_head: Transform3D = Transform3D(Basis.IDENTITY, HEAD.origin)
	var far_out: ChecklistBoardPlace = place()
	far_out.grab(from_head, board, HEAD.origin + Vector3(0.0, 0.0, -3.0))  # Grabbed along a long reach.
	var pushed: float = far_out.drag(from_head, HEAD).origin.distance_to(HEAD.origin)
	var close_in: ChecklistBoardPlace = place()
	close_in.grab(from_head, board, board.origin)
	# The hand reaches past the board and points back at the face: the board would end up at the nose.
	var back: Transform3D = Transform3D(Basis(Vector3.UP, PI), HEAD.origin + Vector3(0.0, 0.0, -1.0))
	var pulled: float = close_in.drag(back, HEAD).origin.distance_to(HEAD.origin)
	if absf(pushed - FAR) > 0.001 or absf(pulled - NEAR) > 0.001:
		return "pushed out to %.3f m, pulled in to %.3f m; limits %s to %s" % [pushed, pulled, NEAR, FAR]
	return ""


func test_a_dragged_board_stands_upright_and_faces_the_head() -> String:
	for towards: Vector3 in [Vector3(1.0, -0.5, -1.0), Vector3(-1.0, 0.6, 0.2), Vector3(0.0, 0.0, -1.0)]:
		var pose: Transform3D = dragged(HEAD.origin + towards)
		var to_head: Vector3 = HEAD.origin - pose.origin
		to_head.y = 0.0
		if pose.basis.y.distance_to(Vector3.UP) > 0.0001:
			return "towards %s the board leans: up is %s" % [towards, pose.basis.y]
		if pose.basis.z.dot(to_head.normalized()) < 0.999:
			return "towards %s the board faces %s, the head is along %s" % [towards, pose.basis.z, to_head]
	return ""


func test_pinned_at_the_base_the_offset_from_the_pilot_survives_a_walk_and_a_hop() -> String:
	var placing: ChecklistBoardPlace = place()
	var seat: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, 0.0))
	var walked: Transform3D = Transform3D(Basis(Vector3.UP, 0.7), Vector3(2.0, 1.2, -1.5))
	var hopped: Transform3D = Transform3D(Basis(Vector3.UP, -2.1), Vector3(-4.0, 1.2, 3.0))
	var room: Transform3D = room_for(seat)
	var board: Transform3D = Transform3D(Basis(Vector3.UP, 0.4), HEAD.origin + Vector3(0.3, -0.2, -0.8))
	placing.set_pinned(true, board, room, true)
	var before: Transform3D = from_pilot(placing.pose_in_rig(room), room, seat)
	for eye: Transform3D in [walked, hopped]:
		var moved: Transform3D = room_for(eye)
		if not placing.has_pose(true) or not near(from_pilot(placing.pose_in_rig(moved), moved, eye), before):
			return "after a move to %s the board is at %s from the pilot, was %s" % [eye.origin,
				from_pilot(placing.pose_in_rig(moved), moved, eye).origin, before.origin]
	return ""


func test_pinned_in_the_cockpit_it_keeps_its_cockpit_pose() -> String:
	var placing: ChecklistBoardPlace = place()
	var board: Transform3D = Transform3D(Basis(Vector3.UP, -0.3), HEAD.origin + Vector3(-0.4, 0.1, -0.7))
	placing.set_pinned(true, board, Transform3D.IDENTITY, false)
	if not placing.has_pose(false) or not near(placing.pose_in_rig(Transform3D.IDENTITY), board):
		return "pinned in the cockpit it stands at %s, was put at %s" % [placing.pose_in_rig(Transform3D.IDENTITY).origin,
			board.origin]
	var unpinned: ChecklistBoardPlace = place()
	unpinned.place_at(board, Transform3D.IDENTITY, false)
	return "" if unpinned.has_pose(false) and near(unpinned.pose_in_rig(Transform3D.IDENTITY), board) \
		else "unpinned in the cockpit it left its place"


func test_unpinned_at_the_base_it_keeps_its_room_position() -> String:
	var placing: ChecklistBoardPlace = place()
	var seat: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, 0.0))
	var walked: Transform3D = Transform3D(Basis(Vector3.UP, 1.1), Vector3(3.0, 1.2, 2.0))
	var room: Transform3D = room_for(seat)
	var board: Transform3D = Transform3D(Basis.IDENTITY, HEAD.origin + Vector3(0.0, 0.0, -0.9))
	placing.drop(board, room, true)
	var in_room: Transform3D = room.affine_inverse() * placing.pose_in_rig(room)
	var moved: Transform3D = room_for(walked)
	var after: Transform3D = moved.affine_inverse() * placing.pose_in_rig(moved)
	if placing.pinned or not near(in_room, after):
		return "unpinned, the board went from %s to %s in the room" % [in_room.origin, after.origin]
	if placing.has_pose(false):
		return "a room place was used with no room around the pilot"
	placing.set_pinned(true, placing.pose_in_rig(moved), moved, true)
	placing.set_pinned(false, placing.pose_in_rig(moved), moved, true)
	var again: Transform3D = moved.affine_inverse() * placing.pose_in_rig(moved)
	return "" if near(again, after) else "pin and unpin moved the board in the room to %s" % again.origin


func test_the_limits_come_from_the_board_file_and_a_bad_pair_is_refused() -> String:
	var spec: ChecklistBoardSpec = ChecklistBoardSpec.load_file()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ChecklistBoardSpec.DEFAULT_FILE))
	if spec.error != "" or not is_equal_approx(spec.place_near_m, float(data["place_near_m"])) \
			or not is_equal_approx(spec.place_far_m, float(data["place_far_m"])):
		return "limits %s to %s, error \"%s\"" % [spec.place_near_m, spec.place_far_m, spec.error]
	data["place_near_m"] = 3.0
	var path: String = "user://test_checklist_board_place_bad.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var bad: ChecklistBoardSpec = ChecklistBoardSpec.load_file(path)
	DirAccess.remove_absolute(path)
	if not bad.error.contains("place_near_m"):
		return "near beyond far was taken: \"%s\"" % bad.error
	return "" if bad.place_near_m < bad.place_far_m else "the defaults were not kept"
