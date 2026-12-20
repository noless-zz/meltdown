extends RefCounted

## The `crew_ranks` check (#2593, part of #2550; CRW-1, CRW-2, ARC-4, decision
## records 0005 and 0017), lane-b's file under `acceptance/checks/`. In
## `suites/m6/look.json`:
##
##     {"id": "crew_ranks", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/crew_ranks_profile.json",
##      "checks": ["no_script_errors", "crew_ranks"]}
##
## The profile is #2592's crew from before ranks existed, so loading it deals
## the spread the owner's own crew got. After the replay the hub opens on that
## run, as `crew_look_check.gd` does, and seats the crew itself. Each miner must
## then wear its own role and rank, every role and every rank must be in the
## tavern, and a rank's bars on the nearest seated miner must be at least
## `MIN_BAR_DEG` tall from the pilot's seat.
##
## A picture is saved as `<step id>_<view>.png` from each of `VIEWS`, all at a
## seated eye's height: the pilot's own seat, from where the wall leaves only
## what the doorway shows, and two by groups in the hall (#2751), as no one place sees every
## chest. Between them they must show every role and every rank, facing the eye
## with nobody in between. A picture that cannot be
## taken is noted and never fails the step. Whether the ranks read at a glance
## stays human-checked in the headset.

const CHECK: String = "crew_ranks"
## #1359's least height for what must be read from the seat.
const MIN_BAR_DEG: float = 0.9
## The pictures by name: the eye and what it looks at, in plan (x, z), and how
## far to each side the eye sees: the seat's is the doorway's width.
const VIEWS: Dictionary[String, Array] = {
	"seat": [Vector2.ZERO, Vector2(-3.55, 0.7), 8.0],
	"tavern_past_the_bar": [Vector2(-10.0, -6.5), Vector2(-11.9, -9.6), 25.0],
	"tavern_hall": [Vector2(-17.5, -4.5), Vector2(-20.7, -6.3), 25.0],
}
const VIEW_FOV_DEG: float = 50.0
## The bars sit on the right of a miner's chest, which curves away: they show to
## an eye at most this far round to the miner's right, and to its left.
const RIGHT_DEG: float = 60.0
const LEFT_DEG: float = 48.0
## Half a miner's chest and an arm: what hides the bars behind it.
const BODY_M: float = 0.27
const PROFILE_FILE: String = "user://meltdown_acceptance_crew_ranks_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_crew_ranks_fitting.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, "the hub did not open"]
	if hub.open_for(level_start.run):
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		verdict = _look(runner, step.id, hub.room, level_start.run.profile, measurements) if arrival == "" \
			else [AcceptanceReport.RESULT_FAIL, arrival]
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


static func _look(runner: AcceptanceRunner, step_id: String, room: HubRoom, profile: Profile,
		measurements: Dictionary) -> Array:
	var crowd: HubTavernCrowd = room.crowd if room != null else null
	if crowd == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no tavern crowd"]
	crowd.settle()
	var all: Array[int] = []
	all.assign(range(crowd.shown()))
	measurements["miners"] = crowd.shown()
	var problem: String = worn_problem(crowd, profile)
	if problem == "":
		problem = missing(crowd, all, "in the tavern")
	var deg: float = nearest_bar_deg(crowd)
	measurements["nearest_seated_bar_deg"] = snappedf(deg, 0.01)
	if problem == "" and deg < MIN_BAR_DEG:
		problem = "a rank's bars are %.2f° tall on the nearest seated miner, under %.2f°" % [deg, MIN_BAR_DEG]
	var chest: float = chest_height(crowd.spec) - room.spec.eye_height
	var pictured: Array[int] = []
	for view: String in VIEWS:
		var eye: Vector2 = VIEWS[view][0]
		var target: Vector2 = VIEWS[view][1]
		var here: Array[int] = readable(crowd, eye, target, VIEWS[view][2])
		pictured.append_array(here)
		measurements[view] = here.map(func(i: int) -> String:
			return "%s rank %d" % [crowd.shown_roles[i], crowd.shown_ranks[i]])
		measurements["screenshot_%s" % view] = LAYOUT_CHECK._view(runner, room, "%s_%s" % [step_id, view],
			Vector3(eye.x, 0.0, eye.y), Vector3(target.x, chest, target.y), VIEW_FOV_DEG)
	if problem == "":
		problem = missing(crowd, pictured, "in the pictures")
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "%d miners show every role and every rank; the bars are %.2f° tall on the nearest seated one" %
		[crowd.shown(), deg]]


## What is wrong with the role and rank `crowd`'s miners wear for `profile`'s crew, or "".
static func worn_problem(crowd: HubTavernCrowd, profile: Profile) -> String:
	if crowd.shown() != profile.crew.size():
		return "a crew of %d showed %d figures" % [profile.crew.size(), crowd.shown()]
	for i: int in crowd.shown():
		var member: Dictionary = profile.crew[i]
		var alpha: float = crowd.customs[i].a
		var role: String = str(member[Profile.CREW_ROLE])
		if HubTavernBadges.badge_of(alpha) != crowd.spec.badges.number(role) \
				or HubTavernBadges.rank_of(alpha) != int(member[Profile.CREW_RANK]):
			return "%s wears badge %d and rank %d" % [member, HubTavernBadges.badge_of(alpha), HubTavernBadges.rank_of(alpha)]
	return ""


## Names a role or rank that none of `miners` has, or "".
static func missing(crowd: HubTavernCrowd, miners: Array[int], where: String) -> String:
	for role: String in crowd.spec.roles:
		if not miners.any(func(i: int) -> bool: return crowd.shown_roles[i] == role):
			return "no %s shows %s" % [role, where]
	for rank: int in range(1, CrewRanks.shipped().count() + 1):
		if not miners.any(func(i: int) -> bool: return crowd.shown_ranks[i] == rank):
			return "no miner of rank %d shows %s" % [rank, where]
	return ""


## How tall, in degrees from the pilot's seat, the lowest bar is on the nearest seated miner.
static func nearest_bar_deg(crowd: HubTavernCrowd) -> float:
	var best: float = INF
	var height: float = INF
	for bar: Dictionary in crowd.spec.ranks.bars:
		height = minf(height, (bar["size"] as Vector3).y)
	for place: Dictionary in crowd.places:
		if float(place["seat"]) > 0.0:
			var lowered: float = crowd.spec.hip - float(place["seat"]) - crowd.spec.sit_lift
			var chest: Vector3 = place["position"] + Vector3.UP * (chest_height(crowd.spec) - lowered)
			best = minf(best, chest.length())
	return HubScreenMeasure.angle_deg(height, best)


## A standing miner's bars above its feet.
static func chest_height(spec: HubTavernCrowdSpec) -> float:
	return (spec.ranks.bars[0]["centre"] as Vector3).y


## The miners whose bars show to `eye` looking at `target` (plan), at most
## `half_deg` to either side and with nobody in between.
static func readable(crowd: HubTavernCrowd, eye: Vector2, target: Vector2, half_deg: float) -> Array[int]:
	var found: Array[int] = []
	var plate: Vector3 = crowd.spec.ranks.plate["centre"]
	for i: int in crowd.shown():
		var turned: Basis = crowd.transforms[i].basis.orthonormalized()  # As drawn: some walk (#2789).
		var offset: Vector3 = turned * Vector3(plate.x, 0.0, plate.z)
		var bars: Vector2 = crowd.spots[i] + Vector2(offset.x, offset.z)
		var to_eye: Vector3 = turned.inverse() * Vector3(eye.x - bars.x, 0.0, eye.y - bars.y)
		var round_right: float = rad_to_deg(atan2(to_eye.x, -to_eye.z))
		if round_right > RIGHT_DEG or round_right < -LEFT_DEG \
				or absf((target - eye).angle_to(bars - eye)) > deg_to_rad(half_deg):
			continue
		var clear: bool = true
		for j: int in crowd.shown():
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(crowd.spots[j], eye, bars)
			clear = clear and (j == i or near.distance_to(crowd.spots[j]) >= BODY_M)
		if clear:
			found.append(i)
	return found


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
