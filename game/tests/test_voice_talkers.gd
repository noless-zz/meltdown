extends RefCounted

## Who is shown as talking and how it looks (#3272, MP-9, MP-10, ARC-4): told from the
## frames that arrive and their loudness, by name in the view and by a loudspeaker over
## the ship. `test_voice_who_talks` has it in a game of three.

const LOUD: float = 0.3


func _talkers() -> VoiceTalkers:
	return VoiceTalkers.new(VoiceTalkersLook.new())


func test_a_pilot_stays_half_a_second_after_the_last_frame() -> String:
	var talkers: VoiceTalkers = _talkers()
	talkers.hear(2, LOUD, 10.0)
	talkers.hear(1, LOUD, 10.3)
	if talkers.talking(10.45) != [1, 2]:
		return "both talk, and it says %s" % [talkers.talking(10.45)]
	if talkers.talking(10.6) != [1] or not talkers.talking(10.9).is_empty():
		return "0.6 s after its last frame ship 2 still talks, or ship 1 does"
	talkers.hear(2, LOUD, 11.0)
	talkers.forget(2)
	return "" if talkers.talking(11.0).is_empty() else "a forgotten ship still talks"


## The gripped controls send all the time.
func test_an_open_microphone_without_a_voice_is_not_talking() -> String:
	var talkers: VoiceTalkers = _talkers()
	for frame: int in 100:
		talkers.hear(1, 0.01, 10.0 + frame * 0.02)
	return "" if talkers.talking(12.0).is_empty() else "a quiet room is shown as talking"


func test_the_speakers_say_how_loud_the_frames_are() -> String:
	var speakers: VoiceSpeakers = VoiceSpeakers.new()
	if not speakers.available:
		speakers.free()
		return "the TwoVoIP extension is missing: run tools/fetch_twovoip.sh, then import the project"
	var tone: float = speakers.feed(1, VoiceTone.frames(10))
	var encoder: Object = ClassDB.instantiate(VoiceCapture.ENCODER_CLASS)
	encoder.call("set_opusoptimizeforvoice", true)
	var quiet: PackedVector2Array = PackedVector2Array()
	quiet.resize(int(encoder.call("get_audiosamplesize")))
	var silent: Array[PackedByteArray] = []
	for index: int in 5:
		encoder.call("push_chunk", quiet)
		silent.append(encoder.call("read_opus_packet", PackedByteArray()))
		encoder.call("drop_chunk")
	var silence: float = speakers.feed(2, silent)
	var nothing: float = speakers.feed(1, [])
	speakers.available = false
	var unknown: float = speakers.feed(3, silent)
	speakers.free()
	if absf(tone - VoiceTone.AMPLITUDE) > 0.06 or silence > 0.001 or nothing != 0.0:
		return "the tone is %.3f, silence %.4f, no frame %.3f" % [tone, silence, nothing]
	return "" if unknown == 1.0 else "without the extension a frame does not count as a voice"


func test_the_names_are_listed_from_the_top_and_the_far_ones_differ() -> String:
	var camera: Node3D = Node3D.new()
	var sign: VoiceTalkersSign = VoiceTalkersSign.hang_under(camera, VoiceTalkersLook.new())
	var problem: String = "it shows before anybody talks" if sign.visible else ""
	sign.show_talking([0, 1, 3] as Array[int], [1] as Array[int])
	if problem == "" and sign.texts() != ["Pilot 1", "Pilot 2, too far", "Pilot 4"]:
		problem = "it lists %s" % [sign.texts()]
	var faces: Array[int] = []
	for icon: MeshInstance3D in sign.icons:
		faces.append(icon.mesh.get_faces().size())
	if problem == "" and (faces[0] != faces[2] or faces[1] >= faces[0] \
			or sign.names[1].modulate == sign.names[0].modulate):
		problem = "a pilot too far away looks like the others: %s" % [faces]
	if problem == "" and not (sign.names[0].position.y < sign.names[1].position.y \
			and sign.names[1].position.y < sign.names[2].position.y):
		problem = "the rows stand on each other"
	sign.show_talking([3] as Array[int], [] as Array[int])
	if problem == "" and (sign.texts() != ["Pilot 4"] or sign.icons[0].mesh.get_faces().size() != faces[0]):
		problem = "with one left it lists %s" % [sign.texts()]
	sign.show_talking([] as Array[int], [] as Array[int])
	if problem == "" and sign.visible:
		problem = "it stays when nobody talks"
	camera.free()
	return problem


## Off the sights, clear of the microphone's sign with its three lines, and not at the red dot.
func test_the_list_stands_over_the_microphone_sign() -> String:
	var look: VoiceTalkersLook = VoiceTalkersLook.new()
	var sign: VoiceSignLook = VoiceSignLook.new()
	for row: int in 3:
		var off: float = rad_to_deg((look.position + Vector3.UP * row * look.number("row_step_m")).angle_to(Vector3.FORWARD))
		if off < 12.0 or off > 30.0:
			return "row %d is %.1f degrees off the line of sight" % [row, off]
	var font: Font = ThemeDB.fallback_font
	var words_top: float = sign.position.y + font.get_height(int(sign.number("font_size"))) * sign.number("pixel_size") \
		* VoiceSignLook.MOST_LINES * 0.5
	var name_low: float = look.position.y - font.get_height(int(look.number("font_size"))) * look.number("pixel_size") * 0.5
	if name_low < words_top:
		return "the lowest name reaches down to %.3f and the microphone's words up to %.3f" % [name_low, words_top]
	return "" if look.position.x > 0.0 and RemarkMark.OFFSET.x < 0.0 else "it is on the red dot's side"


func test_the_mark_over_the_ship_stands_beside_its_word() -> String:
	var mark: PilotMark = PilotMark.create()
	var problem: String = ""
	mark.show_talking(PilotMark.HEARD)
	var alone: AABB = mark.speaker.mesh.get_aabb()
	if not mark.visible or not mark.speaker.visible or mark.text != "" or absf(alone.get_center().x) > 0.1:
		problem = "alone: visible %s, \"%s\", at %s" % [mark.visible, mark.text, alone.get_center()]
	mark.show_state(PilotMark.AWAY)
	var beside: AABB = mark.speaker.mesh.get_aabb()
	var word_left: float = -ThemeDB.fallback_font.get_string_size(mark.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		mark.font_size).x * mark.pixel_size * 0.5
	if problem == "" and (mark.text != "Headset off" or beside.end.x > word_left or beside.end.x < word_left - 0.3):
		problem = "the loudspeaker ends at %.2f and \"%s\" begins at %.2f" % [beside.end.x, mark.text, word_left]
	var near: Color = (mark.speaker.material_override as StandardMaterial3D).albedo_color
	mark.show_talking(PilotMark.TOO_FAR)
	if problem == "" and (mark.speaker.mesh.get_aabb().size.x >= beside.size.x \
			or (mark.speaker.material_override as StandardMaterial3D).albedo_color == near):
		problem = "too far away looks like being heard"
	mark.show_talking("")
	if problem == "" and (mark.speaker.visible or not mark.visible or mark.state != PilotMark.AWAY):
		problem = "after the voice the word is gone, or the loudspeaker stays"
	mark.show_state("")
	if problem == "" and mark.visible:
		problem = "an empty mark is shown"
	mark.free()
	return problem


## The picture of a watched teammate is drawn by another camera, from another side.
func test_the_mark_is_in_the_watching_picture_and_turns_to_it() -> String:
	var mark: PilotMark = PilotMark.create()
	mark.show_talking(PilotMark.HEARD)
	var material: StandardMaterial3D = mark.speaker.material_override as StandardMaterial3D
	var problem: String = "" if mark.speaker.layers & WatchPictureMask.PICTURE_MASK != 0 \
		and material.billboard_mode == BaseMaterial3D.BILLBOARD_ENABLED else "the picture does not show the mark"
	mark.free()
	return problem


func test_the_shipped_files_are_read_and_a_bad_one_refused_whole() -> String:
	var look: VoiceTalkersLook = VoiceTalkersLook.new()
	if look.error != "":
		return look.error
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VoiceTalkersLook.DEFAULT_FILE))
	for change: Array in [["hold_seconds", 0.0], ["voice_peak", "loud"], ["position_m", [0.1, 0.0, 0.5]],
			["heard_color", [1.0]], ["heard_text", "Somebody"], ["far_text", "Pilot {number} is much too far away"],
			["far_text", good["heard_text"]]]:
		var bad: Dictionary = good.duplicate(true)
		bad[change[0]] = change[1]
		if not look.read(bad).begins_with(change[0]):
			return "%s = %s: \"%s\"" % [change[0], change[1], look.read(bad)]
	good.erase("icon_height_m")
	if look.read(good) == "" or look.read([]) == "" or look.number("icon_height_m") <= 0.0:
		return "a file with a key missing, or a list, was taken"
	var marks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PilotMark.FILE))
	return "" if marks.has_all(PilotMark.FALLBACK.keys()) and Color.html_is_valid(marks["heard_color"]) \
		and Color.html_is_valid(marks["too_far_color"]) else "the marks' file lacks a value"
