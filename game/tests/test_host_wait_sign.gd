extends RefCounted

## The sign a co-op joiner reads while its host is quiet (#2930, CMF-3, CMF-8):
## fixed in the cockpit, on every preset, never moving the view, and never seen
## by the host or in solo play.


## A flight that says it waits, as a joiner's does while its host is quiet.
class WaitingFlight:
	extends CoopFlight

	var words: String = ""

	func waiting_words() -> String:
		return words


func test_the_scene_shows_the_sign_in_the_cockpit_on_every_preset_and_moves_nothing() -> String:
	var main: MainScene = _main()
	var sign: HostWaitSign = main.away.wait_sign
	var camera: Node3D = main.get_node("XRRig/Camera") as Node3D
	var problem: String = ""
	if sign == null or sign.get_parent() != main.get_node("XRRig") or sign.visible:
		problem = "the scene has no hidden sign under its rig"
	var flight: WaitingFlight = WaitingFlight.new()
	for number: int in [1, 2, 3, 4]:
		if problem != "":
			break
		main.set_comfort_preset(number)
		var cockpit: Transform3D = main.comfort.cockpit_frame.transform
		var rig_at: Transform3D = (main.get_node("XRRig") as Node3D).transform
		var camera_at: Transform3D = camera.transform
		flight.words = "Waiting for the host"
		main.away.update(main.session, flight, cockpit)
		var ahead: Vector3 = cockpit.affine_inverse() * sign.position
		if not sign.visible or sign.text() != flight.words or ahead.z > -0.3 or absf(ahead.x) > 0.01:
			problem = "preset %d: shown %s, '%s' at %s" % [number, sign.visible, sign.text(), ahead]
		elif camera.transform != camera_at or (main.get_node("XRRig") as Node3D).transform != rig_at:
			problem = "preset %d: the sign moved the view" % number
		flight.words = ""
		main.away.update(main.session, flight, cockpit)
		if problem == "" and sign.visible:
			problem = "preset %d: the sign stayed" % number
	main.free()
	return problem


func test_a_frame_of_the_scene_hands_the_sign_its_flight() -> String:
	var main: MainScene = _main()
	var flight: WaitingFlight = WaitingFlight.new()
	flight.words = "Waiting for the host"
	main.advance_frame(ShipState.TICK_DT)
	var solo: bool = main.away.wait_sign.visible
	main.level_start.coop_flown = flight
	main.advance_frame(ShipState.TICK_DT)
	var joined: bool = main.away.wait_sign.visible
	main.level_start.coop_flown = null
	main.advance_frame(ShipState.TICK_DT)
	var home: bool = main.away.wait_sign.visible
	main.free()
	return "" if not solo and joined and not home else "solo %s, joined %s, home %s" % [solo, joined, home]


func test_a_host_and_a_flight_not_started_wait_for_no_one() -> String:
	var joiner: CoopFlight = CoopFlight.joining(CoopLaunch.new(1, 2, ["", ""] as Array[String]), "127.0.0.1", [])
	return "" if CoopFlight.new().waiting_words() == "" and joiner.waiting_words() == "" else "a sign showed"


func test_the_away_overlay_covers_the_sign() -> String:
	return "" if HostWaitSign.RENDER_PRIORITY < AwayOverlay.SHELL_PRIORITY else "the sign draws over the away overlay"


func test_the_look_is_data_and_a_bad_one_keeps_the_built_in() -> String:
	if HostWaitSign.parse_look(FileAccess.get_file_as_string(HostWaitSign.LOOK_FILE)).is_empty():
		return "the shipped look is rejected"
	for text: String in ["", "[]", "{}",
			'{"position_m": [0, 0, 1], "pixel_size": 0.1, "font_size": 9, "color": [1, 1, 1]}',
			'{"position_m": [0, 0, -2], "pixel_size": 0.1, "font_size": 9, "color": [1, 1, 1]}',
			'{"position_m": [0, 0], "pixel_size": 0.1, "font_size": 9, "color": [1, 1, 1]}',
			'{"position_m": [0, 0, -0.5], "pixel_size": 0, "font_size": 9, "color": [1, 1, 1]}',
			'{"position_m": [0, 0, -0.5], "pixel_size": 0.1, "font_size": 9, "color": ["a", 1, 1]}']:
		if not HostWaitSign.parse_look(text).is_empty():
			return "%s was accepted" % text
	return ""


func _main() -> MainScene:
	var main: MainScene = (load("res://main.tscn") as PackedScene).instantiate() as MainScene
	main.get_node("XRRig").call("build")
	main.call("_ready")
	return main
