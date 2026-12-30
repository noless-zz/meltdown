extends RefCounted

## The parts of a teammate's body in a home base (#3298, MP-10): head and gloves
## where the pilot's are, the body upright under the head and on the floor, the arms
## joined, for a pilot who stands, leans, crouches, looks straight down or reaches.

const FLOOR_Y: float = -1.2


func _look() -> BasePilotLook:
	return BasePilotLook.new()


func _heads() -> Dictionary[String, Transform3D]:
	return {
		"standing": Transform3D(Basis(Vector3.UP, 0.7), Vector3(1.0, 0.0, 2.0)),
		"standing up": Transform3D(Basis.IDENTITY, Vector3(1.0, 0.4, 2.0)),
		"leaning": Transform3D(Basis(Vector3.UP, 2.0) * Basis(Vector3.RIGHT, -0.8), Vector3(1.0, -0.2, 2.0)),
		"looking down": Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, -0.1, 0.0)),
		"head on his shoulder": Transform3D(Basis(Vector3.BACK, 0.9), Vector3.ZERO),
	}


func test_head_and_gloves_are_his_and_the_body_stands_under_the_head() -> String:
	var look: BasePilotLook = _look()
	var heads: Dictionary[String, Transform3D] = _heads()
	for what: String in heads:
		var head: Transform3D = heads[what]
		var left: Transform3D = Transform3D(Basis(Vector3.UP, 1.0), head.origin + Vector3(-0.4, -0.3, 0.1))
		var right: Transform3D = Transform3D(Basis(Vector3.RIGHT, 1.0), head.origin + Vector3(0.4, 0.2, -0.2))
		var bones: Array[Transform3D] = BasePilotPose.bones(look, head, left, right, BasePilotPose.yaw_of(head.basis), FLOOR_Y)
		if bones[BasePilotPose.HEAD] != head or bones[BasePilotPose.GLOVE_LEFT] != left or bones[BasePilotPose.GLOVE_RIGHT] != right:
			return "%s: a hand or the head is elsewhere" % what
		for bone: int in [BasePilotPose.TORSO, BasePilotPose.LEGS]:
			if not bones[bone].basis.y.normalized().is_equal_approx(Vector3.UP):
				return "%s: the body leans" % what
		# Looking straight down, the eyes are ahead of the neck and a little below it.
		var neck: Vector3 = bones[BasePilotPose.TORSO].origin
		if Vector2(neck.x - head.origin.x, neck.z - head.origin.z).length() > 0.2 or neck.y > head.origin.y + 0.1:
			return "%s: the neck is at %s under a head at %s" % [what, neck, head.origin]
		var feet: Vector3 = bones[BasePilotPose.LEGS].origin
		if absf(feet.y - FLOOR_Y) > 0.001 or not is_equal_approx(feet.x, neck.x) or not is_equal_approx(feet.z, neck.z):
			return "%s: the feet are at %s" % [what, feet]
	return ""


func test_the_arms_reach_from_the_shoulders_to_the_hands() -> String:
	var look: BasePilotLook = _look()
	var head: Transform3D = Transform3D.IDENTITY
	var shoulder: Vector3 = look.points["neck_m"] + look.points["shoulder_m"]
	for hand: Vector3 in [Vector3(0.3, -0.4, -0.3), Vector3(0.2, -0.75, 0.0), Vector3(0.5, 0.4, -0.1), Vector3(1.5, 0.5, -1.0),
			Vector3(-0.3, -0.3, -0.3), shoulder, shoulder + Vector3.DOWN * 0.01, Vector3(0.2, -0.25, 0.6)]:
		var right: Transform3D = Transform3D(Basis.IDENTITY, hand - look.points["wrist_m"])
		var bones: Array[Transform3D] = BasePilotPose.bones(look, head, Transform3D.IDENTITY, right, 0.0, FLOOR_Y)
		var upper: Transform3D = bones[BasePilotPose.UPPER_RIGHT]
		var fore: Transform3D = bones[BasePilotPose.FORE_RIGHT]
		if not upper.is_finite() or not fore.is_finite() or upper.basis.determinant() <= 0.0 or fore.basis.determinant() <= 0.0:
			return "with a hand at %s the arm is %s, %s" % [hand, upper, fore]
		if upper.origin.distance_to(shoulder) > 0.001 or (upper * Vector3.DOWN).distance_to(fore.origin) > 0.002 \
				or (fore * Vector3.DOWN).distance_to(hand) > 0.002:
			return "with a hand at %s the arm is apart" % hand
		var span: float = shoulder.distance_to(hand)
		if span > 0.1 and span < 0.5 and absf(upper.basis.y.length() - look.lengths["upper_arm_m"]) > 0.001:
			return "with a hand at %s the upper arm is %.2f long" % [hand, upper.basis.y.length()]
	return ""


func test_an_elbow_bends_down() -> String:
	var look: BasePilotLook = _look()
	for side: float in [-1.0, 1.0]:
		var hand: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.2 * side, -0.25, -0.35))
		var bones: Array[Transform3D] = BasePilotPose.bones(look, Transform3D.IDENTITY, hand, hand, 0.0, FLOOR_Y)
		var elbow: Vector3 = bones[BasePilotPose.FORE_RIGHT if side > 0.0 else BasePilotPose.FORE_LEFT].origin
		if elbow.y > hand.origin.y - 0.05 or elbow.x * side < 0.2:
			return "the elbow at side %d is at %s" % [side, elbow]
	return ""


func test_the_yaw_holds_while_he_looks_straight_up_and_down() -> String:
	for yaw: float in [-2.5, 0.0, 1.2]:
		for pitch: float in [-PI / 2.0, -1.0, 0.0, PI / 2.0]:
			var found: float = BasePilotPose.yaw_of(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch))
			if absf(wrapf(found - yaw, -PI, PI)) > 0.001:
				return "yaw %.2f at pitch %.2f reads %.2f" % [yaw, pitch, found]
	return ""


func test_a_hand_nobody_tracks_hangs_at_his_side() -> String:
	var look: BasePilotLook = _look()
	var head: Transform3D = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(3.0, 0.0, 0.0))
	var right: Vector3 = BasePilotPose.resting_hand(look, head, 1.0).origin - head.origin
	var left: Vector3 = BasePilotPose.resting_hand(look, head, -1.0).origin - head.origin
	# Turned a quarter to the left, his right is at -z.
	return "" if right.z < -0.2 and left.z > 0.2 and right.y < -0.4 and left.y < -0.4 else "they hang at %s and %s" % [right, left]
