extends RefCounted

## The carrier's dig ends when the dig does (#2542, RUN-1, RUN-3, CRW-2, CMF-3,
## DEV-7): once the gauge is full the rock eases to a stop over `stop_seconds`
## and never moves again, the judder falls quiet with it, a load still running
## holds the scene still behind an "Arriving" sign, and the shaft panel only
## shows after the stop.

const FRAME: float = 1.0 / 72.0


static func _write(path: String, values: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(values))
	file.close()


func test_the_shipped_look_stops_in_about_half_a_second_before_the_panel() -> String:
	var look: Dictionary = DigScene.load_file()
	if look.has("error"):
		return "the shipped dig scene is rejected: %s" % look["error"]
	var motion: DigMotion = DigMotion.new(look)
	if motion.stop_seconds < 0.3 or motion.stop_seconds > 0.8:
		return "stop_seconds is %.2f, not about 0.5" % motion.stop_seconds
	if motion.stop_end() > motion.min_seconds + 0.0001:
		return "the rock stops at %.2f s, after the panel's %.2f s" % [motion.stop_end(), motion.min_seconds]
	return ""


func test_the_speed_eases_to_zero_after_the_gauge_fills_and_never_rises_again() -> String:
	var motion: DigMotion = DigMotion.new(DigScene.load_file())
	motion.start(false, 1, 2)
	var last_speed: float = motion.speed()
	var last_travel: float = motion.rock_travel()
	if absf(last_speed - motion.rock_speed_mps) > 0.0001:
		return "the rock starts at %.2f m/s, not full speed" % last_speed
	for i: int in ceili(8.0 / FRAME):
		motion.advance(FRAME)
		var now: float = motion.speed()
		var travel: float = motion.rock_travel()
		if motion.progress() < 1.0 and absf(now - motion.rock_speed_mps) > 0.0001:
			return "frame %d: the rock slowed before the gauge was full" % i
		if motion.progress() >= 1.0 and now > last_speed + 0.000001:
			return "frame %d: the rock sped up after the gauge was full" % i
		if motion.elapsed >= motion.stop_end():
			if now != 0.0:
				return "frame %d (%.2f s): the rock still moves at %.3f m/s" % [i, motion.elapsed, now]
			if travel != last_travel and motion.elapsed - FRAME >= motion.stop_end():
				return "frame %d: the rock moved after it stopped" % i
			if motion.judder() != 0.0:
				return "frame %d: the hangar still judders after the stop" % i
		elif travel <= last_travel:
			return "frame %d: the rock did not move before the stop" % i
		last_speed = now
		last_travel = travel
	return ""


func test_the_travel_is_continuous_through_the_stop() -> String:
	var motion: DigMotion = DigMotion.new(DigScene.load_file())
	motion.start(true, 1, 2)
	var last: float = motion.rock_travel()
	for i: int in ceili(4.0 / FRAME):
		motion.advance(FRAME)
		var step: float = motion.rock_travel() - last
		if step < 0.0 or step > motion.rock_speed_mps * FRAME + 0.0001:
			return "frame %d: the rock jumped %.4f m" % [i, step]
		last = motion.rock_travel()
	return ""


func test_a_slow_load_holds_the_scene_still_with_the_arriving_sign() -> String:
	var scene: DigScene = DigScene.new(DigScene.load_file())
	scene.start(2, Transform3D.IDENTITY, 1, 2)
	scene.loading = true
	var result: String = ""
	var held: PackedFloat32Array = PackedFloat32Array()
	for i: int in ceili(6.0 / FRAME):
		scene.advance(FRAME)
		scene.show_frame()
		var stopped: bool = scene.motion.elapsed >= scene.motion.stop_end()
		if scene.arriving_shown() != stopped:
			result = "frame %d (%.2f s): the sign shows %s" % [i, scene.motion.elapsed, scene.arriving_shown()]
		elif scene.motion.done(scene.loading):
			result = "frame %d: the dig ended while the level still loads" % i
		elif stopped and held.is_empty():
			held = scene.strip_heights()
		elif stopped and scene.strip_heights() != held:
			result = "frame %d: the rock or the hangar moved while it waits for the load" % i
		if result != "":
			break
	if result == "":
		scene.loading = false
		scene.advance(FRAME)
		scene.show_frame()
		if scene.arriving_shown() or not scene.motion.done(scene.loading):
			result = "once the load is done the sign stays or the dig does not end"
	scene.free()
	return result


func test_no_sign_shows_when_nothing_loads() -> String:
	var scene: DigScene = DigScene.new(DigScene.load_file())
	scene.start(1, Transform3D.IDENTITY, 1, 2)
	var result: String = ""
	for i: int in ceili(4.0 / FRAME):
		scene.advance(FRAME)
		scene.show_frame()
		if scene.arriving_shown():
			result = "frame %d: the sign shows with nothing loading" % i
			break
	scene.free()
	return result


func test_the_panel_waits_for_the_stop() -> String:
	var motion: DigMotion = DigMotion.new(DigScene.load_file())
	motion.min_seconds = 0.5  # Shorter than the stop: the stop must still decide.
	motion.start(true, 1, 2)
	motion.advance(motion.stop_end() - FRAME)
	if motion.done(false):
		return "the dig counts as done while the rock still eases"
	motion.advance(FRAME * 2.0)
	return "" if motion.done(false) else "the dig is not done once the rock has stopped"


func test_a_stop_that_runs_past_the_panel_or_a_missing_sign_is_rejected() -> String:
	var path: String = "user://t2542_dig.json"
	var values: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DigScene.DEFAULT_FILE))
	values["stop_seconds"] = 1.5
	_write(path, values)
	var look: Dictionary = DigScene.load_file(path)
	if not look.has("error") or not "stop_seconds" in str(look["error"]):
		DirAccess.remove_absolute(path)
		return "a stop ending after min_seconds was accepted: %s" % look.get("error", "")
	values = JSON.parse_string(FileAccess.get_file_as_string(DigScene.DEFAULT_FILE))
	values.erase("arriving_text")
	_write(path, values)
	look = DigScene.load_file(path)
	DirAccess.remove_absolute(path)
	if not look.has("error") or not "arriving_text" in str(look["error"]):
		return "a look without the arriving sign's words was accepted: %s" % look.get("error", "")
	return ""
