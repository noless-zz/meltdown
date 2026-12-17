extends RefCounted

## Arriving at the base shows no frame of the room from anywhere but the
## pilot's place (#2544, CRW-2, CMF-8, DEV-7). On the headset the owner saw
## "a blip" of the ship between the dock and the seat. The stations' opening
## walk takes each station into use to draw it, and on the walking presets
## the hop followed each one, queuing a second-long hop per station behind the
## arrival's cover; the queue was still playing as the room faded in, so the
## room showed from a station's place and was then hopped away.
##
## Here the arrival is stepped frame by frame through the main scene, from the
## restart press that opens the base until well after the room is clear: on
## every frame either the room's cover is full under the docking scene, or the
## room is shown with the pilot at the place the base opened him at, and no
## hop is under way.

const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const FRAME: float = 1.0 / 72.0
const PROFILE_PATH: String = "user://t2544_profile.json"
const FITTING_PATH: String = "user://t2544_fitting.json"
## The still preset, and a walking one, where the walk's stations used to hop.
const PRESETS: Array[int] = [1, 2]
## Far more frames than the scene, the walk and the fade in take together.
const MAX_FRAMES: int = 2000
## Frames flown on after the room is clear, longer than a queued hop took.
const AFTER_FRAMES: int = 216


func test_every_arrival_frame_is_covered_or_shows_the_room_from_the_pilots_place() -> String:
	for preset: int in PRESETS:
		var main: Node = _run_main(preset)
		var problem: String = _step_arrival(main, preset)
		main.free()
		_clean()
		if problem != "":
			return problem
	return ""


## Loses the ship, presses restart and flies the arrival; "" or the first bad frame.
static func _step_arrival(main: Node, preset: int) -> String:
	var hub: HubWiring = main.get("hub")
	(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
	for i: int in ceili(ROOM_CHECK.LOSE_SECONDS / FRAME):
		ROOM_CHECK._frame(main, {})
	ROOM_CHECK._frame(main, {DestroyedWiring.RESTART_BUTTON: true})
	if not hub.is_open() or hub.hop == null or hub.launching.dock == null:
		return "preset %d: the base did not open in the room with its places and docking scene" % preset
	var launch: HubLaunch = hub.launching
	var seat: Transform3D = hub.hop.eye()  # Where the base opened him, under the full cover.
	var covered: int = 0
	var shown: int = 0
	var clear_at: int = -1
	for frame: int in MAX_FRAMES:
		ROOM_CHECK._frame(main, {})
		var cover: float = ROOM_CHECK.room_fade(launch)
		var problem: String = _judge_frame(hub, cover, seat)
		if problem != "":
			return "preset %d, frame %d: %s" % [preset, frame, problem]
		if cover >= 1.0:
			covered += 1
		else:
			shown += 1
		if clear_at < 0 and cover <= 0.0:
			clear_at = frame
		if clear_at >= 0 and frame - clear_at >= AFTER_FRAMES:
			break
	if clear_at < 0:
		return "preset %d: the room never cleared" % preset
	if covered * FRAME < launch.dock.motion.min_seconds - FRAME or shown == 0:
		return "preset %d: %d covered and %d shown frames do not test the arrival" % [preset, covered, shown]
	if not hub.room.pilot_eye.is_equal_approx(seat):
		return "preset %d: the room hangs the pilot at %s, not where it opened him at %s" % [preset,
			hub.room.pilot_eye.origin, seat.origin]
	return ""


## "" when this frame is either fully covered under the docking scene, or
## shows the room with the pilot at `seat` and no hop under way.
static func _judge_frame(hub: HubWiring, cover: float, seat: Transform3D) -> String:
	if not hub.room.visible:
		return "the room is hidden while the base is open"
	if cover >= 1.0:
		return "" if hub.launching.docking() or not hub.launching.holding() else \
			"the arrival holds its cover with no docking scene over it"
	if hub.hop.hopping() or hub.launching.cover > 0.0:
		return "a hop runs (cover %.3f) while the room shows at %.3f" % [hub.launching.cover, 1.0 - cover]
	if not hub.hop.eye().is_equal_approx(seat):
		return "the room shows at %.3f from %s, not from the pilot's place %s" % [1.0 - cover,
			hub.hop.eye().origin, seat.origin]
	if not hub.room.pilot_eye.is_equal_approx(seat):
		return "the room hangs the pilot at %s while it shows" % hub.room.pilot_eye.origin
	return ""


static func _run_main(preset: int) -> Node:
	_clean()
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", preset)
	var level_start: LevelStart = main.get("level_start")
	var run: RunWiring = RunWiring.new(12345, ProfileStore.new(PROFILE_PATH), func() -> int: return 77,
		"{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}", false)
	run.ship.fittings = FittingStore.new(FITTING_PATH)
	level_start.run = run
	level_start.source = run.level_source()
	(main.get("destroyed") as DestroyedWiring).escape.run = run
	main.call("restart_level")
	return main


static func _clean() -> void:
	for path: String in [PROFILE_PATH, FITTING_PATH]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
