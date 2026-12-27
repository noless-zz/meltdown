extends RefCounted

## Remarks during a run (#2548, DEV-7, ARC-3, MP-2): a held chord keeps a
## record with its clip, picture, seed, level, place, run time and build; the
## records survive closing the game; and making remarks changes nothing in
## the simulation.

const FOLDER: String = "user://test_remarks"
const LEFT: String = "left_stick_click"
const RIGHT: String = "right_stick_click"
const FRAME: float = 1.0 / 72.0

var _now: float = 0.0


func _clock() -> float:
	return _now


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)


func _wiring(recorder: ChecklistRecorder, rig: Node3D = null) -> RemarkWiring:
	_clear()
	_now = 0.0
	var wiring: RemarkWiring = RemarkWiring.new()
	wiring.rules = RemarkRules.new()
	wiring.rules.folder = FOLDER
	wiring.recorder = recorder
	wiring.picture = RemarkPicture.new(3)
	wiring.picture.grab = func() -> Variant:
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.2, 0.4, 0.6))
		return image
	wiring.clock = _clock
	wiring.attach(rig, "abc1234")
	return wiring


func _values(buttons: Dictionary) -> Dictionary:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = buttons
	return values


## Flies `frames` frames of `session` with `buttons` held through `wiring`.
func _frames(wiring: RemarkWiring, session: LocalSession, buttons: Dictionary, frames: int) -> void:
	for _frame: int in frames:
		wiring.read(_values(buttons))
		session.advance(FRAME)
		wiring.update(session, "level 2 of 5, seed:77", DevMenuPlaces.MINE)
		_now += FRAME


func _session() -> LocalSession:
	return LevelStart.tunnel_session(LatestInputSource.new())


func test_a_held_chord_keeps_a_whole_record_that_survives_closing_the_game() -> String:
	var wiring: RemarkWiring = _wiring(ChecklistFakeRecorder.new())
	var session: LocalSession = _session()
	_frames(wiring, session, {}, 30)
	_frames(wiring, session, {LEFT: true, RIGHT: true}, 72)
	if not wiring.recording:
		return "holding both clicks did not record"
	_frames(wiring, session, {}, 5)
	var record: RemarkRecord = wiring.last
	if record == null:
		return "no remark was kept (%s)" % wiring.error
	if record.clip == "" or record.picture == "":
		return "clip '%s' (%s), picture '%s' (%s)" % [record.clip, record.clip_note, record.picture, record.picture_note]
	for file: String in [record.clip, record.picture]:
		if not FileAccess.file_exists(FOLDER.path_join(file)):
			return "%s is listed but not in the folder" % file
	if record.mine_seed != session.sim.run_seed or record.level != "level 2 of 5, seed:77" \
			or record.place != DevMenuPlaces.MINE or record.build != "abc1234" or record.coop:
		return "record says %s" % record.to_dict()
	if record.tick < 24 or absf(record.run_seconds - record.tick * ShipState.TICK_DT) > 0.001:
		return "tick %d, run time %.3f s" % [record.tick, record.run_seconds]
	var reopened: RemarkStore = RemarkStore.new(FOLDER)
	var problem: String = reopened.load_list()
	if problem != "" or reopened.records.size() != 1:
		return "after reopening: %d records (%s)" % [reopened.records.size(), problem]
	if reopened.records[0].to_dict() != record.to_dict():
		return "reopened %s, kept %s" % [reopened.records[0].to_dict(), record.to_dict()]
	_clear()
	return ""


func test_a_large_seed_survives_the_saved_list() -> String:
	_clear()
	var store: RemarkStore = RemarkStore.new(FOLDER)
	var record: RemarkRecord = RemarkRecord.new()
	record.mine_seed = 9007199254740993  # Above 2^53: a JSON number would lose the last digit.
	store.add(record)
	var reopened: RemarkStore = RemarkStore.new(FOLDER)
	reopened.load_list()
	_clear()
	if reopened.records.size() != 1 or reopened.records[0].mine_seed != record.mine_seed:
		return "seed read back as %s" % (reopened.records[0].mine_seed if not reopened.records.is_empty() else "nothing")
	return ""


func test_a_slip_shorter_than_the_minimum_keeps_nothing() -> String:
	var recorder: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var wiring: RemarkWiring = _wiring(recorder)
	var session: LocalSession = _session()
	_frames(wiring, session, {LEFT: true, RIGHT: true}, 10)
	_frames(wiring, session, {}, 5)
	var files: PackedStringArray = DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray()
	_clear()
	if wiring.last != null or recorder.cancelled != 1 or not files.is_empty():
		return "a 0.14 s slip kept %s, cancelled %d, files %s" % [wiring.last, recorder.cancelled, files]
	return ""


func test_without_the_microphone_the_remark_is_kept_and_says_why() -> String:
	var recorder: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	recorder.state = ChecklistRecorder.REFUSED
	var wiring: RemarkWiring = _wiring(recorder)
	_frames(wiring, _session(), {RemarkHold.KEYBOARD_BUTTON: true}, 60)
	_frames(wiring, _session(), {}, 5)
	var record: RemarkRecord = wiring.last
	_clear()
	if record == null or record.clip != "" or record.clip_note != "microphone not allowed" or record.picture == "":
		return "kept %s" % (record.to_dict() if record != null else "nothing")
	return ""


func test_the_limit_ends_a_remark_and_a_held_control_starts_no_second() -> String:
	var wiring: RemarkWiring = _wiring(ChecklistFakeRecorder.new())
	wiring.rules.max_seconds = 1.0
	var session: LocalSession = _session()
	_frames(wiring, session, {LEFT: true, RIGHT: true}, 72 * 3)
	var kept: int = wiring.store.records.size()
	_clear()
	if wiring.recording or kept != 1:
		return "after 3 s held with a 1 s limit: recording %s, %d remarks" % [wiring.recording, kept]
	return ""


func test_the_mark_shows_only_while_recording() -> String:
	var rig: Node3D = Node3D.new()
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera"
	rig.add_child(camera)
	var wiring: RemarkWiring = _wiring(ChecklistFakeRecorder.new(), rig)
	var session: LocalSession = _session()
	var problem: String = ""
	if wiring.mark == null or wiring.mark.get_parent() != camera or wiring.mark.visible:
		problem = "no hidden mark under the camera"
	_frames(wiring, session, {LEFT: true, RIGHT: true}, 40)
	if problem == "" and not wiring.mark.visible:
		problem = "the mark did not show while recording"
	_frames(wiring, session, {}, 5)
	if problem == "" and wiring.mark.visible:
		problem = "the mark stayed after the remark"
	rig.free()
	_clear()
	return problem


func test_remarks_change_nothing_in_the_simulation() -> String:
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	var plain_input: LatestInputSource = LatestInputSource.new()
	var remark_input: LatestInputSource = LatestInputSource.new()
	var plain: LocalSession = LevelStart.tunnel_session(plain_input)
	var with_remarks: LocalSession = LevelStart.tunnel_session(remark_input)
	var wiring: RemarkWiring = _wiring(ChecklistFakeRecorder.new())
	for frame: int in 400:
		var values: Dictionary = ControllerSampler.idle_values()
		values["left_stick"] = Vector2(0.3 * sin(frame * 0.05), 0.6)
		values["right_stick"] = Vector2(0.4, 0.2 * cos(frame * 0.03))
		var held: Dictionary = values.duplicate()
		# Three remarks while flying: both clicks from frames 50, 170 and 290, 60 frames each. The
		# thumbs lean on the sticks meanwhile and let go for a frame after; the plain flight, which
		# makes no remark, lets the sticks go for all of that (#3154).
		if frame % 120 >= 50 and frame % 120 < 110:
			held["buttons"] = {LEFT: true, RIGHT: true}
			values = ControllerSampler.idle_values()
		elif frame % 120 == 110:
			values = ControllerSampler.idle_values()
			held = values
		plain_input.set_input(ControllerSampler.map_values(mapping, values))
		remark_input.set_input(ControllerSampler.map_values(mapping, wiring.read(held)))
		plain.advance(FRAME)
		with_remarks.advance(FRAME)
		wiring.update(with_remarks, "test tunnel", DevMenuPlaces.MINE)
		_now += FRAME
	var kept: int = wiring.store.records.size()
	_clear()
	if kept != 3:
		return "test is wrong: %d remarks were made, not 3" % kept
	if plain.sim.tick != with_remarks.sim.tick or plain.sim.state_hash() != with_remarks.sim.state_hash():
		return "hash %d at tick %d with remarks, %d at tick %d without" % [with_remarks.sim.state_hash(),
				with_remarks.sim.tick, plain.sim.state_hash(), plain.sim.tick]
	return ""
