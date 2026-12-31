extends "res://tests/hub_dock_checks.gd"

## The pilots of one lobby in one home base (#3298; COOP-7, MP-10, CRW-2) in the main
## scene, over 127.0.0.1: who is drawn, where and with which number, who is not, and
## what the others hear of this pilot.

const AT: Vector3 = Vector3(1.0, 0.0, -1.5)


func _pose_of(mate: CoopLobbyGuest, base: int, at: Vector3) -> void:
	var head: Transform3D = Transform3D(Basis.IDENTITY, at)
	mate.lobby.poses.stand(base, head, head.translated(Vector3(-0.3, -0.4, 0.0)), head.translated(Vector3(0.3, -0.4, 0.0)))


func _drawn(id: int) -> BasePilot:
	var body: BasePilot = _hub.pilots.view.body_of(id)
	return body if body != null and body.visible else null


func _count() -> int:
	return _hub.pilots.view.bodies.filter(func(body: BasePilot) -> bool: return body.visible).size()


func test_a_visitor_is_drawn_where_he_stands_and_fades_as_he_leaves() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _host_two()
	if problem == "" and _count() != 0:
		problem = "%d pilots are drawn while everyone is at home" % _count()
	_pose_of(_mates[1], 1, AT)
	if problem == "" and not _until(func() -> bool: return _drawn(3) != null and _drawn(3).opacity() >= 1.0):
		problem = "the visitor is not drawn"
	if problem == "" and (_count() != 1 or _drawn(3).number != 3 or _drawn(3).drawn[0].origin.distance_to(AT) > 0.01):
		problem = "%d are drawn, the visitor as pilot %d at %s" % [_count(), _drawn(3).number, _drawn(3).drawn[0].origin]
	_mates[0].stop()  # Pilot 2 leaves the lobby, so the visitor is the second on the board now.
	if problem == "" and not _until(func() -> bool: return _drawn(3) != null and _drawn(3).number == 2):
		problem = "his number is not his place on the board"
	_pose_of(_mates[1], 3, AT)
	if problem == "" and not _until(func() -> bool: return _count() == 0):
		problem = "he is still drawn after he went home"
	return _done(problem)


## This pilot is heard in the base he is in, from the moment the room is that base,
## and never at a place he does not stand at there.
func test_he_is_heard_where_he_stands_in_the_base_he_visits() -> String:
	for preset: int in [1, 3]:
		var problem: String = _open(preset)
		if problem == "":
			problem = _host_two()
		if problem == "":
			problem = _hears()
		problem = _done(problem)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func _hears() -> String:
	var mate: CoopLobby = _mates[0].lobby
	_pose_of(_mates[0], 2, AT)
	var visit: String = HubDock.VISIT + "2"
	if not AcceptanceBaseWalk.choose_station(_main, _hub, HubDock.STATION):
		return "the hatch was not taken into use"
	if not AcceptanceBaseWalk.press_in_station(_main, _hub, {"action": HubText.ACTION_OUTSIDE, "station": HubDock.STATION, "do": visit}):
		return "the hatch offers no way"
	var arrival: Transform3D = _hub.hop.places.arrival_eye()
	for frame: int in TRIES:
		_step()
		OS.delay_usec(200)
		if _hub.visit.card == null and _count() > 0:
			return "the teammate is drawn in the base he is not in"
		if mate.poses.present(mate) == [1]:
			var head: Transform3D = mate.poses.newest(1).at(CoopLobbyPose.HEAD)
			if head.origin.distance_to(arrival.origin) > 0.05 or head.basis.z.dot(arrival.basis.z) < 0.9:
				return "he is heard at %s, not at the hatch with his back to it, %s" % [head, arrival]
			if _drawn(2) != null and _drawn(2).opacity() >= 1.0:
				return "" if _drawn(2).drawn[0].origin.distance_to(AT) < 0.01 else "the teammate stands elsewhere"
	return "the two never met"


## Whoever stood in the base he leaves does not fade out in the next one: he is gone
## in the frame that shows it.
func test_who_stood_in_the_base_he_left_is_gone_at_once() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _host_two()
	_pose_of(_mates[0], 1, AT)
	if problem == "" and not _until(func() -> bool: return _drawn(2) != null and _drawn(2).opacity() >= 1.0):
		problem = "the visitor is not drawn"
	if problem == "":
		problem = _leaves_him_behind()
	return _done(problem)


func _leaves_him_behind() -> String:
	if not AcceptanceBaseWalk.choose_station(_main, _hub, HubDock.STATION):
		return "the hatch was not taken into use"
	if not AcceptanceBaseWalk.press_in_station(_main, _hub, {"action": HubText.ACTION_OUTSIDE, "station": HubDock.STATION, "do": HubDock.VISIT + "3"}):
		return "the hatch offers no way"
	for frame: int in TRIES:
		var was_drawn: bool = _drawn(2) != null
		_step()
		if _hub.visit.card != null:
			if not was_drawn:
				return "he was gone before the base changed; the test proves nothing"
			return "" if _count() == 0 else "he is still drawn in the next base"
	return "the base never changed"


func test_nobody_is_left_when_the_base_closes_or_the_lobby_goes() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _host_two()
	_pose_of(_mates[0], 1, AT)
	if problem == "" and not _until(func() -> bool: return _drawn(2) != null):
		problem = "the visitor is not drawn"
	_hub.coop.press(CoopStationRows.LEAVE)
	if problem == "" and not _until(func() -> bool: return _count() == 0):
		problem = "he is drawn without a lobby"
	if problem == "":
		problem = _host_two_again()
	if problem == "" and not _until(func() -> bool: return _count() == 1):
		problem = "the next visitor is not drawn"
	_hub.close()
	if problem == "" and _count() != 0:
		problem = "%d pilots stay in a closed base" % _count()
	return _done(problem)


func _host_two_again() -> String:
	for mate: CoopLobbyGuest in _mates:
		mate.stop()
	_mates.clear()
	var problem: String = _host_two()
	_pose_of(_mates[0], 1, AT)
	return problem


## A hand is where its controller is, or at his side while nothing tracks it.
func test_the_hands_are_the_controllers() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _host_two()
	var right: Transform3D = Transform3D(Basis(Vector3.RIGHT, 0.4), _hub._camera.position + Vector3(0.3, -0.2, -0.4))
	AimHand.script_pose(_hub.aiming.rig, AimHand.RIGHT, right)
	_pose_of(_mates[0], 1, AT)
	var mate: CoopLobby = _mates[0].lobby
	if problem == "" and not _until(func() -> bool: return mate.poses.present(mate) == [1]):
		problem = "the visitor hears nobody"
	if problem == "":
		for frame: int in 40:
			_step()
			OS.delay_usec(500)
		var heard: CoopLobbyPose = mate.poses.newest(1)
		var wanted: Transform3D = _hub.room.transform.affine_inverse() * right
		if heard.places[CoopLobbyPose.RIGHT].distance_to(wanted.origin) > 0.01:
			problem = "the right hand is at %s, not %s" % [heard.places[CoopLobbyPose.RIGHT], wanted.origin]
		elif heard.places[CoopLobbyPose.LEFT].y > heard.places[CoopLobbyPose.HEAD].y - 0.4:
			problem = "the left hand does not hang"
	AimHand.clear_scripted(_hub.aiming.rig)
	return _done(problem)
