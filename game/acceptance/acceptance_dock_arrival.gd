class_name AcceptanceDockArrival
extends RefCounted

## The `dock_scene` check's arrival at the home base, flown frame by frame in
## parts with drawn frames between each part and its picture (#2722, CRW-2,
## CMF-8, DEV-6). Taken in the frame that moved them, the clamps were saved
## where they started, half a metre from where the scene had them (#2687's
## fault): a moved node reaches the renderer only when the frame ends. So each
## picture is its own step of `AcceptanceDrawnBase.run`, which waits for drawn
## frames after the flying step before it; the runner holds the scene still
## meanwhile, so the picture shows the frame the flying stopped on.
##
## The rules each frame is judged by are the check's (`dock_scene_check.gd`).
## Lives in `acceptance/`, not `checks/`: every script there is read as a check file.

const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const FRAME: float = 1.0 / 72.0
## Far more frames than the scene, the walk and the fade in take together.
const MAX_FRAMES: int = 2000
## The pictures, in the order they are taken; `shut` is the last fully covered
## frame with the scene's end pose: clamps closed, doors shut.
const SHOTS: Array[String] = ["start", "mid", "shut", "room", "settled"]

var base: AcceptanceDrawnBase = null
var step_id: String = ""
var hub: HubWiring = null
var launch: HubLaunch = null
var bay: AcceptanceDockPieces = null
var watch_seconds: float = 0.0
## Where the base opened the pilot, under the full cover.
var seat: Transform3D = Transform3D.IDENTITY
## The last frame judged, -1 before the first; the frame the room cleared on, or -1.
var frame: int = -1
var clear_at: int = -1
var walk_frames: int = 0
var covered: int = 0


func _init(p_base: AcceptanceDrawnBase, p_step_id: String) -> void:
	base = p_base
	step_id = p_step_id


## The work after the opening, as `AcceptanceDrawnBase.run` steps: each flying
## part, then its picture after drawn frames.
func steps() -> Array[Callable]:
	return [shoot.bind("start"), fly_to_mid, shoot.bind("mid"), fly_to_shut, shoot.bind("shut"),
		fly_to_clear, shoot.bind("room"), watch, shoot.bind("settled"), sum_up] as Array[Callable]


## Checks the docking scene as the base opens; "" or what is wrong.
func begin(p_hub: HubWiring, watch: Variant) -> String:
	hub = p_hub
	launch = hub.launching
	if launch.dock == null:
		return "the base opened without a docking scene"
	if watch is String:
		return watch
	watch_seconds = float(watch)
	bay = AcceptanceDockPieces.new()
	if bay.error != "":
		return "the docking scene's file is rejected: %s" % bay.error
	base.measured["bay_pieces"] = bay.pieces.size()
	seat = eye(hub)
	base.measured["still"] = launch.dock.motion.still
	if not launch.docking():
		return "the docking scene is not playing as the base opens"
	var pieces: Array[MeshInstance3D] = launch.dock.hangar_pieces()
	var blocked: String = AcceptanceOpenPort.walls(pieces, launch.dock.hangar_look)
	return blocked if blocked != "" else AcceptanceOpenPort.rock(pieces, launch.dock.hangar_look)


func shoot(what: String) -> String:
	base.measured["screenshot_%s" % what] = ROOM_CHECK._screenshot(base.runner, "%s_dock_%s" % [step_id, what])
	return ""


## Half way through the scene's least time.
func fly_to_mid() -> String:
	var mid: int = ceili(launch.dock.motion.min_seconds * 0.5 / FRAME)
	return _fly(func() -> bool: return frame >= mid)


## The last fully covered frame: the scene's least time ends with the next and
## the walk is over, so the cover starts to clear (`HubLaunch.advance`). Its end
## pose must stand, doors shut, as when it ends. Should the walk end
## unforeseen, the first clearing frame is taken.
func fly_to_shut() -> String:
	var motion: DockMotion = launch.dock.motion
	var problem: String = _fly(func() -> bool:
		var walking: bool = hub.stations != null and hub.stations.opening()
		return ROOM_CHECK.room_fade(launch) < 1.0 or (motion.elapsed + FRAME >= motion.min_seconds and not walking))
	base.measured["shut_frame"] = frame
	base.measured["shut_cover"] = snappedf(ROOM_CHECK.room_fade(launch), 0.001)
	if problem == "" and clear_at < 0:
		var lost: String = bay.misplaced(launch.dock)
		if lost != "":
			problem = "frame %d, the last before the cover clears: %s" % [frame, lost]
	return problem


func fly_to_clear() -> String:
	var problem: String = _fly(func() -> bool: return false)
	base.measured["walk_frames"] = walk_frames
	base.measured["covered_seconds"] = snappedf(covered * FRAME, 0.01)
	if problem != "":
		return problem
	if covered * FRAME < launch.dock.motion.min_seconds - FRAME:
		return "the room was covered %.2f s, under the scene's %.1f s" % [covered * FRAME, launch.dock.motion.min_seconds]
	if launch.docking() or launch.dock.visible:
		return "the docking scene still shows over the clear room"
	return ""


## Judges the `watch_seconds` after the clear frame, flying each; "" when all
## show the room from `seat`, or a line naming the first that does not.
func watch() -> String:
	for after: int in ceili(watch_seconds / FRAME) + 1:
		if after > 0:
			ROOM_CHECK._frame(base.runner.main, {})
		var problem: String = frame_problem(hub, seat)
		if problem != "":
			return "frame %d, %.2f s after the room cleared: %s" % [clear_at + after, after * FRAME, problem]
	base.measured["watched_seconds"] = watch_seconds
	return ""


func sum_up() -> String:
	base.summary = "the room stayed covered %.2f s (walk %d frames) under the %s docking scene, then still for %.1f s" % [
		covered * FRAME, walk_frames, "still" if launch.dock.motion.still else "flying", watch_seconds]
	return ""


## Flies and judges frames until `stop` holds of the last one judged or the
## room is clear; "" or the first problem.
func _fly(stop: Callable) -> String:
	while clear_at < 0:
		if frame >= MAX_FRAMES:
			return "the room never cleared after %d frames" % MAX_FRAMES
		if frame >= 0:
			ROOM_CHECK._frame(base.runner.main, {})
		frame += 1
		var problem: String = _judge_frame()
		if problem != "":
			return problem
		if clear_at < 0 and stop.call():
			return ""
	return ""


## This frame by the rules of the scene: the walk only under the full cover,
## the bay drawn while it covers the room and in place as it clears.
func _judge_frame() -> String:
	var walking: bool = hub.stations != null and hub.stations.opening()
	var cover: float = ROOM_CHECK.room_fade(launch)
	if walking:
		walk_frames += 1
	if walking and (cover < 1.0 or not launch.docking()):
		return "frame %d: the walk runs with the room's cover at %.3f, scene %s" % [
			frame, cover, "playing" if launch.docking() else "stopped"]
	if cover >= 1.0:
		covered += 1
	var lost: String = bay.undrawn(launch.dock) if cover >= 1.0 else bay.misplaced(launch.dock)
	if lost != "":
		return "frame %d of the docking scene, %s: %s" % [frame, "playing" if cover >= 1.0 else "ending", lost]
	if cover <= 0.0:
		clear_at = frame
	return ""


## "" when this frame shows the clear room with the pilot at `p_seat`, by the
## rule of `test_hub_arrival_no_blip.gd`.
static func frame_problem(p_hub: HubWiring, p_seat: Transform3D) -> String:
	if not p_hub.is_open() or not p_hub.room.visible:
		return "the base's room is hidden"
	var p_launch: HubLaunch = p_hub.launching
	if p_launch.is_launching():
		return "a launch runs (cover %.3f)" % p_launch.fade.cover()
	if p_launch.cover > 0.0 or (p_hub.hop != null and p_hub.hop.hopping()):
		return "a hop runs (cover %.3f)" % p_launch.cover
	if ROOM_CHECK.room_fade(p_launch) > 0.0:
		return "the room is covered again at %.3f" % ROOM_CHECK.room_fade(p_launch)
	if not eye(p_hub).is_equal_approx(p_seat) or not p_hub.room.pilot_eye.is_equal_approx(p_seat):
		return "the pilot is at %s, not at %s where the base opened him" % [p_hub.room.pilot_eye.origin, p_seat.origin]
	return ""


## The pilot's eye in the room: the hops' when the room has places, else the seat's.
static func eye(p_hub: HubWiring) -> Transform3D:
	return p_hub.hop.eye() if p_hub.hop != null else p_hub.room.pilot_eye
