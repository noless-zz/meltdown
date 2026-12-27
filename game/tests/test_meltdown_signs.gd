extends RefCounted

## The signs over the console while the mine melts down in co-op (#3107, RUN-2,
## MP-8, COOP-4, CMF-8): seen from the eye point no two of them overlap,
## whichever are up together, and a pilot the agreed game has out of the mine
## keeps the countdown but is not told to escape. The signs hang where the
## scene's own wirings put them, on a rig built here.

const HOST_WORDS: String = "Waiting for the host"
const COUNTDOWN: String = MeltdownCue.COUNTDOWN_NAME
const LINE: String = MeltdownCue.LINE_NAME
const ARROW: String = MeltdownCue.ARROW_NAME
## Seconds of the meltdown left: long enough to go, and in the last stretch.
const EARLY: int = 90
const LATE: int = 20
## The eye point and the places a seated head sways to around it, metres. The
## signs hang at different depths, so they shift against each other: before
## #3107 a head 2 cm up had the host's words in the countdown.
const EYES: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0.03, 0), Vector3(0, -0.03, 0), Vector3(0.03, 0, 0),
	Vector3(-0.03, 0, 0), Vector3(0, 0, 0.03), Vector3(0, 0, -0.03)]


## A joiner's flight that says it waits for its host.
class WaitingFlight:
	extends CoopFlight

	var words: String = ""

	func waiting_words() -> String:
		return words


## One pilot's cockpit in a meltdown, solo or in a team of three.
class Cockpit:
	extends RefCounted

	var rig: Node3D = Node3D.new()
	var world: Node3D = Node3D.new()
	var panel: StatusPanel = StatusPanel.new()
	var session: LocalSession = LocalSession.new(3107)
	var away: CoopAwayWiring = CoopAwayWiring.new()
	var escape: EscapeCueWiring = EscapeCueWiring.new()
	var flight: WaitingFlight = null

	func _init(coop: bool) -> void:
		world.add_child(rig)
		rig.add_child(panel)
		panel.transform = StatusPanel.rig_transform(Transform3D.IDENTITY)
		away.attach(rig)
		if coop:
			var game: HostedCoop = HostedCoop.new()
			game.client = NetClient.new(Sim.new(3107, 3))
			game.client.own_ship = 0
			game.client.enable_prediction()
			session.fly_hosted(game)
			flight = WaitingFlight.new()
		session.sim.reactor = ReactorState.parse_json(CoopOutFirstFlight.REACTOR_JSON)
		session.sim.reactor.destroyed = true
		escape.route_wiring = MapRouteWiring.new()
		escape.route_wiring.route = KnownRoute.new()
		escape.route_wiring.route.points_mm = [Vector3i.ZERO, Vector3i(0, 0, -9000)] as Array[Vector3i]
		escape.attach(world, session)

	## The frame's names of what shows, with `seconds` of the meltdown left.
	func shown(seconds: int) -> Array[String]:
		session.sim.reactor.meltdown_ticks_left = seconds * ReactorState.TICKS_PER_SECOND
		away.update(null, flight)
		CoopOutWiring.update_on(rig, session, flight, false, Transform3D.IDENTITY)
		escape.update(session, panel)
		var names: Array[String] = []
		for label: Label3D in labels():
			names.append(str(label.name) if label.get_parent() is MeltdownCue else str(label.get_parent().name))
		if escape.cue.arrow.visible:
			names.append(ARROW)
		names.sort()
		return names

	## The letters over the console that show; the panel's own rows hang below.
	func labels() -> Array[Label3D]:
		var found: Array[Label3D] = []
		for sign: Node in rig.get_children():
			if sign == panel or not (sign as Node3D).visible:
				continue
			for part: Node in sign.get_children():
				if part is Label3D and (part as Label3D).visible:
					found.append(part as Label3D)
		return found

	func free_nodes() -> void:
		away.overlay.free()
		world.free()


func test_no_two_signs_overlap_from_the_eye() -> String:
	# [out of the mine, what the host sign says, how many signs with letters show]
	var cases: Array[Array] = [[false, HOST_WORDS, 3], [false, "Waiting for Pilot 2, Pilot 3, Pilot 4", 3],
		[true, "", 2], [true, HOST_WORDS, 2]]
	for case: Array in cases:
		for seconds: int in [EARLY, LATE]:
			var cockpit: Cockpit = Cockpit.new(true)
			cockpit.session.hosted.client.sim.ships[0].escaped = case[0]
			cockpit.flight.words = case[1]
			var names: Array[String] = cockpit.shown(seconds)
			var labels: Array[Label3D] = cockpit.labels()
			var problem: String = "" if labels.size() == case[2] else "%d signs show" % labels.size()
			for eye: Vector3 in EYES:
				if problem == "":
					problem = _overlap(labels, eye)
			cockpit.free_nodes()
			if problem != "":
				return "out %s, host sign \"%s\", %d s left: %s of %s" % [case[0], case[1], seconds, problem, names]
	return ""


func test_a_pilot_who_is_out_keeps_the_countdown_and_is_not_told_to_escape() -> String:
	var cockpit: Cockpit = Cockpit.new(true)
	var game: NetClient = cockpit.session.hosted.client
	var all: Array[String] = [ARROW, COUNTDOWN, LINE]
	var out: Array[String] = [COUNTDOWN, EscapedSign.SIGN_NAME]
	out.sort()
	var problem: String = ""
	for seconds: int in [EARLY, LATE]:
		game.sim.ships[0].escaped = false
		game.sim.ships[1].escaped = true  # A teammate's escape changes nothing here.
		cockpit.session.sim.ships[0].escaped = true  # Only a guess: the way out stays.
		var guessed: Array[String] = cockpit.shown(seconds)
		game.sim.ships[0].escaped = true
		cockpit.session.sim.ships[0].escaped = false  # The agreed game decides alone.
		var agreed: Array[String] = cockpit.shown(seconds)
		if guessed != all or agreed != out:
			problem = "%d s left: flying shows %s, out shows %s" % [seconds, guessed, agreed]
			break
	cockpit.free_nodes()
	return problem


func test_solo_shows_everything_as_before() -> String:
	var cockpit: Cockpit = Cockpit.new(false)
	var early: Array[String] = cockpit.shown(EARLY)
	var late: Array[String] = cockpit.shown(LATE)
	cockpit.free_nodes()
	var all: Array[String] = [ARROW, COUNTDOWN, LINE]
	return "" if early == all and late == all else "solo shows %s, then %s" % [early, late]


## Which of `labels` cover each other as seen from `eye`, or "".
static func _overlap(labels: Array[Label3D], eye: Vector3) -> String:
	for first: int in labels.size():
		var seen: Rect2 = _seen(labels[first], eye)
		if seen.size.y < 0.02:
			return "\"%s\" was not measured" % labels[first].text
		for second: int in range(first + 1, labels.size()):
			if seen.intersects(_seen(labels[second], eye)):
				return "from %s \"%s\" covers \"%s\"" % [eye, labels[first].text, labels[second].text]
	return ""


## The box `label`'s letters and their outline fill as seen from `eye`, a point
## from the rig's origin, the eye point here, on a plane 1 m ahead of it. It is taken from the font's
## glyphs: the lines' own boxes leave room under digits, and a `Label3D` outside
## the tree has no box yet.
static func _seen(label: Label3D, eye: Vector3) -> Rect2:
	var font: Font = label.font if label.font != null else ThemeDB.fallback_font
	var lines: PackedStringArray = label.text.split("\n")
	var high: float = font.get_height(label.font_size)
	var ink: Rect2 = Rect2()
	for index: int in lines.size():
		# From the label's centre, y down, as fonts measure.
		var baseline: float = (index - lines.size() / 2.0) * high + font.get_ascent(label.font_size)
		var across: float = font.get_string_size(lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
		for letter: String in lines[index]:
			var tall: Vector2 = _above_and_below(font, label.font_size, letter)
			if tall.y > tall.x:
				var row: Rect2 = Rect2(-across / 2.0, baseline + tall.x, across, tall.y - tall.x)
				ink = row if ink.size == Vector2.ZERO else ink.merge(row)
	ink = ink.grow(label.outline_size)
	var at: Vector3 = (label.get_parent() as Node3D).transform * label.position - eye
	var size: Vector2 = ink.size * label.pixel_size
	var corner: Vector2 = Vector2(at.x, at.y) + Vector2(ink.position.x, -ink.end.y) * label.pixel_size
	return Rect2(corner / -at.z, size / -at.z)


## Where `letter`'s ink begins and ends from the baseline, y down, in pixels.
static func _above_and_below(font: Font, font_size: int, letter: String) -> Vector2:
	var text: TextServer = TextServerManager.get_primary_interface()
	var size: Vector2i = Vector2i(font_size, 0)
	for face: RID in font.get_rids():
		if text.font_has_char(face, letter.unicode_at(0)):
			var glyph: int = text.font_get_glyph_index(face, font_size, letter.unicode_at(0), 0)
			var top: float = text.font_get_glyph_offset(face, size, glyph).y
			return Vector2(top, top + text.font_get_glyph_size(face, size, glyph).y)
	return Vector2.ZERO
