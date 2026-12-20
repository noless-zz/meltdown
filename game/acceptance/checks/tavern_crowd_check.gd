extends RefCounted

## The `tavern_crowd` check (#1769, part 2 of #1757; CRW-1, CRW-2, GFX-2,
## decision record 0005), lane-a's file under `acceptance/checks/`. In
## `suites/m6/look.json`:
##
##     {"id": "tavern_crowd", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "tavern_crowd"]}
##
## After the replay the hub opens on the run in the home base room and the
## arrival fade is waited out (`AcceptanceDrawnBase`, #2718). The room must hold
## the tavern's crowd. Then crews of each size in `COUNTS` are seated in turn,
## their roles and ranks taken in turn from the data (`crew_of`), and each must
## show exactly that many figures; the tavern is saved as
## `<step id>_<count>.png` from a standing pilot's eye in front of its
## doorway, as `base_layout` takes it. The largest crew's clock then runs on by
## `WALK_S` (#2789): some of its miners must have walked off, as data allows,
## each shown once and striding on the way (#2790), his legs still again when he stands. The hall is pictured from above before and after, the same view, as
## `<step id>_hall.png` and `<step id>_hall_walked.png`; the doorway shows too little of it.
##
## Last the hall is filled (`hall.max_miners`) and pictured from inside as
## `<step id>_full.png`, the release's `full_tavern` (#2590): how many figures
## and stand-ins it shows is reported, and the step fails when that picture is
## one flat colour. Every picture waits for drawn frames after the crew it
## shows was seated, and between the steps the crowd does not move by itself, so
## the pictures are the same every run. The run's own crew is seated again at
## the end. A screenshot that cannot be taken is noted and never fails the
## step. Whether each miner reads as a person, and a full tavern as a crowd,
## stays human-checked in the headset.

const CHECK: String = "tavern_crowd"
const COUNTS: Array[int] = [0, 1, 5, 60]
## How long the last crew is left to walk: longer than a walker's first stay.
const WALK_S: float = 40.0
## A walker has walked when he is farther than this from his own place.
const WALKED_M: float = 1.0
## The hall's pictures: the eye and what it looks at, [x, metres above the floor, z].
const HALL_EYE: Vector3 = Vector3(-6.0, 5.0, -1.5)
const HALL_TARGET: Vector3 = Vector3(-16.5, 0.0, -3.0)
## The full hall's picture: its name, the eye and what it looks at, as above.
const FULL_SHOT: String = "full"
const FULL_EYE: Vector3 = Vector3(-5.0, 3.0, -9.0)
const FULL_TARGET: Vector3 = Vector3(-20.0, 0.2, 1.5)
const FULL_FOV_DEG: float = 60.0
const PROFILE_FILE: String = "user://meltdown_acceptance_tavern_crowd_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_tavern_crowd_fitting.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	frames.on_end(_give_back.bind(base))
	var steps: Array[Callable] = [_hold.bind(base)]
	for count: int in COUNTS:
		steps.append(_seat.bind(base, count))
		steps.append(_shoot_doorway.bind(base, step.id, count))
	steps.append_array([_walk.bind(base, step.id), _shoot_hall.bind(base, step.id, "hall_walked"),
		_fill.bind(base), _shoot_full.bind(base, step.id)])
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The roles and ranks of a crew of `count`, each taken in turn. The ranks start
## one further on each time round, so that a role is not always of one rank.
static func crew_of(count: int, role_ids: Array[String], rank_count: int) -> Dictionary:
	var roles: Array[String] = []
	var ranks: Array[int] = []
	for i: int in count:
		roles.append(role_ids[i % role_ids.size()])
		ranks.append((i + i / rank_count) % rank_count + 1)
	return {"roles": roles, "ranks": ranks}


## Keeps the crowd still but for what the steps do: frames drawn in between would walk it on.
static func _hold(base: AcceptanceDrawnBase) -> String:
	var crowd: HubTavernCrowd = base.hub.room.crowd if base.hub.room != null else null
	if crowd == null:
		return "the base has no tavern crowd"
	crowd.set_process(false)
	base.measured["places"] = crowd.places.size()
	base.measured["shown"] = {}
	return ""


static func _give_back(base: AcceptanceDrawnBase) -> void:
	var crowd: HubTavernCrowd = base.hub.room.crowd if base.hub != null and base.hub.room != null else null
	if crowd == null:
		return
	var profile: Profile = (base.runner.main.get("level_start") as LevelStart).run.profile
	crowd.seat(CrewRoster.roles_of(profile), CrewRoster.ranks_of(profile))
	crowd.set_process(true)


## Seats `count` miners with the pilot at `viewer` and draws them; what is wrong, or "".
static func _seat(base: AcceptanceDrawnBase, count: int, viewer: Vector3 = Vector3.ZERO) -> String:
	var crowd: HubTavernCrowd = base.hub.room.crowd
	var role_ids: Array[String] = []
	role_ids.assign(crowd.spec.roles.keys())
	role_ids.sort()
	var crew: Dictionary = crew_of(count, role_ids, CrewRanks.shipped().count())
	crowd.split_from = viewer
	var shown: int = crowd.seat(crew["roles"], crew["ranks"])
	crowd.settle()  # Seating draws over the next frames (#2584), by the process held here.
	base.measured["shown"][str(count)] = shown
	return "" if shown == count else "a crew of %d showed %d figures" % [count, shown]


static func _shoot_doorway(base: AcceptanceDrawnBase, step_id: String, count: int) -> String:
	var room: HubRoom = base.hub.room
	var centre: Vector2 = (room.spec.side_rooms[0]["rect"] as Rect2).get_center()
	base.measured["screenshot_%d" % count] = LAYOUT_CHECK._view(base.runner, room, "%s_%d" % [step_id, count],
		LAYOUT_CHECK.before_door(room), Vector3(centre.x, 0.9 - room.spec.eye_height, centre.y))
	return ""


static func _walk(base: AcceptanceDrawnBase, step_id: String) -> String:
	_shoot_hall(base, step_id, "hall")
	return _judge_walk(base.hub.room.crowd, base.measured)


static func _shoot_hall(base: AcceptanceDrawnBase, step_id: String, what: String) -> String:
	var down: Vector3 = Vector3.DOWN * base.hub.room.spec.eye_height
	base.measured["screenshot_%s" % what] = LAYOUT_CHECK._view(base.runner, base.hub.room, "%s_%s" % [step_id, what],
		HALL_EYE + down, HALL_TARGET + down)
	return ""


## The hall with as many miners as its data allows, seen by a pilot at the picture's eye.
static func _fill(base: AcceptanceDrawnBase) -> String:
	var crowd: HubTavernCrowd = base.hub.room.crowd
	var problem: String = _seat(base, crowd.spec.hall.max_miners, FULL_EYE + Vector3.DOWN * base.hub.room.spec.eye_height)
	base.measured["full_figures"] = crowd.multimesh.visible_instance_count
	base.measured["full_stand_ins"] = crowd.far.multimesh.visible_instance_count
	var drawn: int = base.measured["full_figures"] + base.measured["full_stand_ins"]
	if problem == "" and drawn != crowd.shown():
		problem = "%d of %d miners are drawn in the full hall" % [drawn, crowd.shown()]
	return problem


static func _shoot_full(base: AcceptanceDrawnBase, step_id: String) -> String:
	var measured: Dictionary = base.measured
	var down: Vector3 = Vector3.DOWN * base.hub.room.spec.eye_height
	var shot: String = LAYOUT_CHECK._view(base.runner, base.hub.room, "%s_%s" % [step_id, FULL_SHOT],
		FULL_EYE + down, FULL_TARGET + down, FULL_FOV_DEG)
	measured["screenshot_%s" % FULL_SHOT] = shot
	base.summary = "crews of %s showed that many figures among %d places, and %d miners walked off; the full hall shows %d figures and %d stand-ins" % [
		COUNTS, measured["places"], measured["walked"], measured["full_figures"], measured["full_stand_ins"]]
	if shot.begins_with("skipped"):
		base.unjudged = "; its picture was not judged (%s)" % shot
		return ""
	return flat_problem(Image.load_from_file(shot), measured)


## Why `image` does not show the full hall, or "". What is flat is `view_not_flat`'s measure.
static func flat_problem(image: Image, measured: Dictionary) -> String:
	if image == null:
		return "the picture of the full hall cannot be read"
	var limits: AcceptanceViewFlatCheck = AcceptanceViewFlatCheck.from_file()
	var sample: Dictionary = limits.sample(image, 0.0)
	measured["full_stddev"] = sample["stddev"]
	measured["full_colours"] = sample["colours"]
	if not sample["flat"]:
		return ""
	return "the picture of the full hall is one flat colour (luminance spread %.4f, %d colours)" % [sample["stddev"], sample["colours"]]


## Lets the crew shown walk for `WALK_S` with the pilot in his seat; what is wrong, or "".
static func _judge_walk(crowd: HubTavernCrowd, measurements: Dictionary) -> String:
	var most_written: int = 0
	var strode: Dictionary[int, bool] = {}
	for frame: int in roundi(WALK_S / ROOM_CHECK.FRAME):
		most_written = maxi(most_written, crowd.advance(ROOM_CHECK.FRAME, Vector3.ZERO))
		for walker: HubTavernWalker in crowd.walkers.list:
			if HubTavernBadges.gait_of(crowd.customs[walker.home].a) > 0:
				strode[walker.home] = true
	var walked: int = 0
	for i: int in crowd.shown():
		walked += 1 if crowd.transforms[i].origin.distance_to(crowd.placed(i).origin) > WALKED_M else 0
	measurements["walkers"] = crowd.walkers.list.size()
	measurements["walked"] = walked
	measurements["strode"] = strode.size()
	measurements["walk_writes_in_a_frame"] = most_written
	var drawn: int = crowd.multimesh.visible_instance_count + crowd.far.multimesh.visible_instance_count
	if drawn != crowd.shown():
		return "%d of %d miners are drawn after the walk" % [drawn, crowd.shown()]
	if most_written > int(crowd.spec.standing["walk_writes_per_frame"]):
		return "%d instances were written for walkers in a frame" % most_written
	if walked == 0 and int(crowd.spec.standing["walkers"]) > 0:
		return "no miner walked off in %.0f s" % WALK_S
	if strode.size() < walked and crowd.spec.motion.stride > 0.0:
		return "%d miners walked off but only %d moved their legs" % [walked, strode.size()]
	return ""
