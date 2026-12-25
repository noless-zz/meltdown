extends RefCounted

## A home base with a crew whose stories are open, a pilot's eye and hand to ask
## them with, and what must hold of a sign wherever it shows (#2939; CRW-5,
## CMF-3). A base script, so the stories' tests keep under the 300-line limit
## (#3026).

const FRAME: float = 1.0 / 72.0
const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]

var _room: HubRoom = null
var _stories: HubStories = null
var _profile: Profile = null


func _make(count: int) -> void:
	_room = HubRoom.new()
	_stories = HubStories.for_room(_room)
	_profile = Profile.new()
	for i: int in count:
		_profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: ROLES[i % ROLES.size()], Profile.CREW_RANK: 1})
	_room.seat_crew(CrewRoster.roles_of(_profile), CrewRoster.ranks_of(_profile))
	_stories.open(_profile, _roles())


static func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


func _done(problem: String) -> String:
	_room.free()
	return problem


static func _look(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(to - from), from)


func _rest(eye: Transform3D, aim: Variant, seconds: float = 1.0) -> void:
	for i: int in ceili(seconds / FRAME):
		_stories.follow(eye, aim, FRAME)


## The hand of a pilot whose eye is at `eye`.
static func _hand(eye: Transform3D) -> Vector3:
	return eye * Vector3(0.2, -0.35, -0.3)


## What is wrong with the sign as read from `eye`, or "".
func _sign_problem(eye: Vector3) -> String:
	var sign: HubStorySign = _stories.sign
	var screen: Dictionary = HubScreenLook.load_file()
	var sizes: Array[Dictionary] = HubScreenMeasure.label_sizes(sign, _room, screen["cap_height_ratio"],
		screen["vertical_fov_deg"], screen["eye_height_px"])
	if not sign.visible or sizes.size() != 1:
		return "the sign shows %d labels" % sizes.size()
	var distance: float = eye.distance_to(sign.position)
	var deg: float = HubScreenMeasure.angle_deg(sizes[0]["cap_m"], distance)
	var px: float = HubScreenMeasure.pixels(sizes[0]["cap_m"], distance, screen["vertical_fov_deg"], screen["eye_height_px"])
	if deg < float(screen["min_text_deg"]) or px < float(screen["min_text_px"]):
		return "the letters are %.2f° and %.1f px at %.1f m" % [deg, px, distance]
	if sign.basis.z.normalized().dot((eye - sign.position).normalized()) < 0.999:
		return "the sign does not face the pilot"
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
		var at: Vector3 = sign.transform * Vector3(corner.x * sign.size_m.x, corner.y * sign.size_m.y, 0.0)
		if not _stories.finder.sight.inside.has_point(at):
			return "a corner of the sign is out of the tavern at %s" % at
		if not _stories.finder.sight.clear(eye, at):
			return "the wall hides a corner of the sign at %s" % at
	var pointer: Node3D = sign.get_node("Pointer") as Node3D
	if pointer.visible:  # From the plate's edge to his side, as seen from the eye.
		var end: Vector3 = sign.transform * pointer.transform * Vector3(0.5, 0.0, 0.0)
		var chest: Vector3 = _stories.finder.chest(_stories.shown)
		if (end - eye).angle_to(chest - eye) > (sign.position - eye).angle_to(chest - eye) * 0.5:
			return "the sign's line does not lead to its miner"
	return ""
