extends RefCounted

## The sign a co-op pilot reads who is out before the team (#3000, COOP-4,
## CMF-3, CMF-8): when it shows, what it says, and that it stays in the cockpit
## on every preset without moving the view.

const TWO: String = "You are out\n2 ships still in the mine"
const ONE: String = "You are out\n1 ship still in the mine"


## A joiner's flight that says it waits for its host.
class WaitingFlight:
	extends CoopFlight

	var words: String = ""

	func waiting_words() -> String:
		return words


func test_it_follows_the_agreed_ships_until_the_level_ends() -> String:
	var session: LocalSession = _coop(4)
	var agreed: Sim = session.hosted.client.sim
	var rig: Node3D = Node3D.new()
	var read: Array[String] = [_read(rig, session)]
	agreed.ships[0].escaped = true
	agreed.ships[3].hull = 0.0
	read.append(_read(rig, session))
	agreed.ships[2].hull = 0.0  # Lost, not out: it counts the same.
	read.append(_read(rig, session))
	agreed.ships[1].escaped = true
	read.append(_read(rig, session))
	rig.free()
	return "" if read == ["", TWO, ONE, ""] else "read %s" % [read]


func test_a_guessed_escape_a_lost_pilot_and_solo_show_nothing() -> String:
	var rig: Node3D = Node3D.new()
	var session: LocalSession = _coop(3)
	session.sim.ships[0].escaped = true
	var guessed: String = _read(rig, session)
	var agreed: Sim = session.hosted.client.sim
	agreed.ships[0].hull = 0.0
	agreed.ships[1].escaped = true
	var lost: String = _read(rig, session)
	rig.free()
	var alone: Node3D = Node3D.new()
	var solo: LocalSession = LocalSession.new(1)
	solo.sim.ships[0].escaped = true
	CoopOutWiring.update_on(alone, solo, null, false, Transform3D.IDENTITY)
	var made: int = alone.get_child_count()
	alone.free()
	return "" if guessed == "" and lost == "" and made == 0 else \
		"a guess read \"%s\", a lost pilot \"%s\", solo made %d signs" % [guessed, lost, made]


func test_the_hosts_silence_and_the_base_come_first() -> String:
	var rig: Node3D = Node3D.new()
	var session: LocalSession = _coop(3)
	session.hosted.client.sim.ships[0].escaped = true
	var flight: WaitingFlight = WaitingFlight.new()
	var flying: String = _read(rig, session, flight)
	flight.words = "Waiting for the host"
	var silent: String = _read(rig, session, flight)
	flight.words = ""
	var back: String = _read(rig, session, flight)
	flight.end_reason = "the host left the game"
	var ended: String = _read(rig, session, flight)
	var base: String = _read(rig, session, null, true)
	rig.free()
	return "" if [flying, silent, back, ended, base] == [TWO, "", TWO, "", ""] else \
		"flying \"%s\", host silent \"%s\", back \"%s\", ended \"%s\", at the base \"%s\"" % [
			flying, silent, back, ended, base]


func test_the_scene_shows_it_in_the_cockpit_on_every_preset_and_moves_nothing() -> String:
	var main: MainScene = (load("res://main.tscn") as PackedScene).instantiate() as MainScene
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var rig: Node3D = main.get_node("XRRig") as Node3D
	var camera: Node3D = main.get_node("XRRig/Camera") as Node3D
	main.advance_frame(ShipState.TICK_DT)
	var problem: String = "" if rig.get_node_or_null(EscapedSign.SIGN_NAME) == null else "solo has a sign"
	main.session = _coop(3)
	for number: int in [1, 2, 3, 4]:
		if problem != "":
			break
		main.set_comfort_preset(number)
		main.session.hosted.client.sim.ships[0].escaped = false
		main.advance_frame(ShipState.TICK_DT)
		var sign: EscapedSign = rig.get_node(EscapedSign.SIGN_NAME) as EscapedSign
		var hidden: bool = not sign.visible
		var rig_at: Transform3D = rig.transform
		var camera_at: Transform3D = camera.transform
		main.session.hosted.client.sim.ships[0].escaped = true
		main.advance_frame(ShipState.TICK_DT)
		var ahead: Vector3 = main.comfort.cockpit_frame.transform.affine_inverse() * sign.position
		if not hidden or not sign.visible or sign.text() != TWO or ahead.z > -0.3 or absf(ahead.x) > 0.01:
			problem = "preset %d: hidden %s, then shown %s, \"%s\" at %s" % [number, hidden, sign.visible, sign.text(), ahead]
		elif camera.transform != camera_at or rig.transform != rig_at:
			problem = "preset %d: the sign moved the view" % number
	main.free()
	return problem


## A pilot is only ever out during the meltdown, so its countdown may be up too.
func test_it_hangs_clear_above_the_meltdown_countdown() -> String:
	var sign: EscapedSign = EscapedSign.new()
	sign.show_left(2, Transform3D.IDENTITY)
	var label: Label3D = sign.get_child(0) as Label3D
	var cue: MeltdownCue = MeltdownCue.new()
	var bottom: float = _edge(sign.position, label.get_aabb().size.y * -0.5)
	var top: float = _edge(cue.countdown.position, cue.countdown.font_size * cue.countdown.pixel_size * 0.5)
	sign.free()
	cue.free()
	return "" if bottom > top else "the sign's lower edge is at %.3f, the countdown's upper at %.3f" % [bottom, top]


func test_the_look_and_the_words_are_data_and_bad_ones_keep_the_built_in() -> String:
	if HostWaitSign.parse_look(FileAccess.get_file_as_string(EscapedSign.SIGN_LOOK)).is_empty():
		return "the shipped look is rejected"
	if EscapedSign.parse_words(FileAccess.get_file_as_string(EscapedSign.WORDS_FILE)).is_empty():
		return "the shipped words are rejected"
	for text: String in ["", "[]", "{}", '{"one": "a"}', '{"one": "a", "many": "b"}', '{"one": 1, "many": "{count}"}',
			'{"one": "", "many": "{count}"}', '{"one": "a\\nb\\nc", "many": "{count}"}',
			'{"one": "a", "many": "{count}", "none": "c"}', '{"one": "%s", "many": "{count}"}' % "a".repeat(41)]:
		if not EscapedSign.parse_words(text).is_empty():
			return "%s was accepted" % text
	return ""


## A co-op game of `ships` that no network moves: its agreed sim and its
## guessed one stay as a test sets them.
static func _coop(ships: int) -> LocalSession:
	var coop: HostedCoop = HostedCoop.new()
	coop.client = NetClient.new(Sim.new(3000, ships))
	coop.client.own_ship = 0
	coop.client.enable_prediction()
	coop.others.follow(coop.client)
	coop.others.take(coop.client.sim, 0, coop.client.heads)
	var session: LocalSession = LocalSession.new(3000)
	session.fly_hosted(coop)
	return session


static func _read(rig: Node3D, session: LocalSession, flight: CoopFlight = null, at_base: bool = false) -> String:
	CoopOutWiring.update_on(rig, session, flight, at_base, Transform3D.IDENTITY)
	var sign: EscapedSign = rig.get_node(EscapedSign.SIGN_NAME) as EscapedSign
	return sign.text() if sign.visible else ""


## How high the edge `half_height` from `at` is seen from the eye, as a slope.
static func _edge(at: Vector3, half_height: float) -> float:
	return (at.y + half_height) / -at.z
