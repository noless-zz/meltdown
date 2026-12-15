extends RefCounted

## The stress scene's view update cuts, part 3 (#2411, PRF-2, PRF-8): the
## robot view writes a robot's transform and paint only when they changed,
## the projectile view hides and does not pose a bolt behind the eye and
## writes only a bolt that moved, neither builds new arrays or dictionaries
## on a frame with nothing new, and the combat sound does nothing on a frame
## with no new tick. What is drawn and heard stays the same.

const ROBOTS_DIR: String = "res://data/robots"


static func _robot(position: Vector3) -> RobotState:
	return RobotState.new(RobotDef.parse_json(FileAccess.get_file_as_string("%s/drone.json" % ROBOTS_DIR)), position)


static func _list(robots: Array) -> Array[RobotState]:
	var typed: Array[RobotState] = []
	typed.assign(robots)
	return typed


static func _shot(position: Vector3) -> Projectile:
	return Projectile.new(position, Vector3(0.0, 0.0, -60.0), 0, 30, 10.0)


func test_a_still_robot_is_not_posed_or_painted_again() -> String:
	var view: RobotView = RobotView.new()
	view.clock_s = 1.0
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -10)), _robot(Vector3(3, 0, -10))])
	view.show_robots(robots, robots, 1.0)
	var problem: String = ""
	if view.posed_last != 2 or view.painted_last != 2:
		problem = "first frame posed %d and painted %d of 2" % [view.posed_last, view.painted_last]
	view.clock_s = 1.02
	view.show_robots(robots, robots, 1.0)
	if problem == "" and (view.updated_last != 2 or view.posed_last != 0 or view.painted_last != 0):
		problem = "a still frame drew %d, posed %d and painted %d; expected 2, 0, 0" % [
			view.updated_last, view.posed_last, view.painted_last]
	var moved: Array[RobotState] = _list([robots[0], _robot(Vector3(3, 0.05, -10))])
	view.show_robots(robots, moved, 1.0)
	if problem == "" and view.posed_last != 1:
		problem = "one robot moved, %d posed" % view.posed_last
	elif problem == "" and view.node(1).position.distance_to(Vector3(3, 0.05, -10)) > 1e-4:
		problem = "the moved robot is drawn at %s" % view.node(1).position
	view.free()
	return problem


func test_a_hit_robot_is_painted_and_its_flash_still_shows() -> String:
	var view: RobotView = RobotView.new()
	view.clock_s = 1.0
	var before: Array[RobotState] = _list([_robot(Vector3(0, 0, -10))])
	view.show_robots(before, before, 1.0)
	var shown: Color = RobotSkin.shown_color(view.body_material(0))
	var hit: RobotState = _robot(Vector3(0, 0, -10))
	hit.hull = before[0].hull * 0.9
	var after: Array[RobotState] = _list([hit])
	view.clock_s = 1.01
	view.show_robots(before, after, 1.0)
	var problem: String = ""
	if view.painted_last != 1:
		problem = "the hit robot was painted %d times" % view.painted_last
	elif RobotSkin.shown_color(view.body_material(0)).is_equal_approx(shown):
		problem = "the hit robot shows no flash"
	view.free()
	return problem


func test_the_glow_parts_match_the_glow() -> String:
	var effects: Dictionary = RobotLook.DEFAULT_EFFECTS
	for case: Array in [[1.0, 0.05, 3.0], [0.2, INF, 3.01], [0.2, 0.0, 3.3], [0.9, -1.0, 0.0]]:
		var glow: Dictionary = RobotHitTracker.glow(effects, case[0], case[1], case[2])
		if not is_equal_approx(glow["flash"], RobotHitTracker.flash_share(effects, case[1])):
			return "flash %s against %s for %s" % [glow["flash"], RobotHitTracker.flash_share(effects, case[1]), case]
		if not is_equal_approx(glow["brightness"], RobotHitTracker.brightness(effects, case[0], case[2])):
			return "brightness differs for %s" % [case]
	return ""


func test_a_frame_with_no_burst_builds_no_burst_list() -> String:
	var tracker: RobotHitTracker = RobotHitTracker.new()
	var list: Array[Dictionary] = tracker.bursts
	tracker.prune_bursts(5.0, 1.0)
	if not is_same(list, tracker.bursts):
		return "pruning nothing replaced the burst list"
	tracker.bursts.append({"position": Vector3.ZERO, "id": "drone", "radius": 1.0, "start": 1.0})
	tracker.bursts.append({"position": Vector3.ZERO, "id": "drone", "radius": 1.0, "start": 4.5})
	tracker.prune_bursts(5.0, 1.0)
	if tracker.bursts.size() != 1 or float(tracker.bursts[0]["start"]) != 4.5:
		return "pruning left %s; only the burst at 4.5 is young" % [tracker.bursts]
	return ""


func test_a_bolt_behind_the_eye_is_hidden_and_not_posed() -> String:
	var view: ProjectileView = ProjectileView.new()
	view.view_cone = ViewCone.new(Vector3.ZERO, Vector3.FORWARD)
	var shots: Array[Projectile] = [_shot(Vector3(0, 0, -20)), _shot(Vector3(0, 0, 40))]
	view.show_projectiles(shots, 1.0)
	var problem: String = ""
	if not view.bolt(0).visible or view.bolt(1).visible:
		problem = "drawn: ahead %s, behind %s" % [view.bolt(0).visible, view.bolt(1).visible]
	elif view.updated_last != 1 or view.posed_last != 1:
		problem = "%d bolts drawn and %d posed; only the one ahead should be" % [view.updated_last, view.posed_last]
	elif view.bolt(1).transform != Transform3D():
		problem = "the bolt behind was posed"
	if problem == "":
		view.view_cone = null
		view.show_projectiles(shots, 1.0)
		if not view.bolt(1).visible or view.bolt(1).position.distance_to(Vector3(0, 0, 40)) > 1e-4:
			problem = "the bolt behind is not drawn where it is once in view"
	view.free()
	return problem


func test_an_unmoved_bolt_and_its_full_trail_are_not_written_again() -> String:
	var view: ProjectileView = ProjectileView.new()
	var shot: Projectile = _shot(Vector3(0, 0, -20))
	var shots: Array[Projectile] = [shot]
	view.show_projectiles(shots, 1.0)
	for tick: int in 3:
		shot.advance()
		view.show_projectiles(shots, 1.0)
	var trail_pose: Transform3D = view.trail(0).transform
	view.show_projectiles(shots, 1.0)
	var problem: String = ""
	if view.posed_last != 0:
		problem = "a frame with the bolt where it was posed %d" % view.posed_last
	elif view.trail(0).transform != trail_pose:
		problem = "the full trail moved"
	view.show_projectiles(shots, 0.5)
	if problem == "" and view.posed_last != 1:
		problem = "a frame halfway between ticks posed %d bolts, not 1" % view.posed_last
	view.free()
	return problem


func test_the_same_bolts_build_no_new_list_or_map() -> String:
	var view: ProjectileView = ProjectileView.new()
	var shots: Array[Projectile] = [_shot(Vector3(0, 0, -20)), _shot(Vector3(1, 0, -20))]
	view.show_projectiles(shots, 0.0)
	view.show_projectiles(shots, 0.3)
	var seen: Dictionary = view._first_seen
	var positions: Array[Vector3] = view._positions
	view.show_projectiles(shots, 0.6)
	var problem: String = ""
	if not is_same(seen, view._first_seen):
		problem = "the bolts' first positions were rebuilt for the same bolts"
	elif not is_same(positions, view._positions):
		problem = "the position list was rebuilt"
	shots.remove_at(0)
	view.show_projectiles(shots, 0.6)
	if problem == "" and (view._first_seen.size() != 1 or not view._first_seen.has(shots[0])):
		problem = "a bolt gone is still remembered: %d" % view._first_seen.size()
	view.free()
	return problem


func test_combat_sound_does_nothing_without_a_new_tick() -> String:
	var world: Node3D = Node3D.new()
	var sound: CombatSound = CombatSound.new()
	sound.attach(world)
	var session: LocalSession = LocalSession.new()
	session.advance(ShipState.TICK_DT)
	sound.feed(session)
	var problem: String = ""
	if sound.fed != 1:
		problem = "the first tick was fed %d times" % sound.fed
	session.advance(ShipState.TICK_DT * 0.3)
	sound.feed(session)
	if problem == "" and sound.fed != 1:
		problem = "a frame with no new tick was fed"
	session.advance(ShipState.TICK_DT * 0.8)
	sound.feed(session)
	if problem == "" and sound.fed != 2:
		problem = "the next tick was not fed"
	world.free()
	return problem
