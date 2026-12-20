extends RefCounted

## The tavern's miners stride, shift their weight and look about (#2790, part of
## #2521 and #2520; CRW-1, CRW-2, GFX-2, PRF-1, PRF-4, ARC-4, DEV-7): a planted
## foot stays where it was put down, what the instance carries still gives role,
## badge, rank and seat, nobody who only stands costs a write, neighbours are
## out of step, and the numbers are data.

const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
const FIGURE_SHADER: String = "res://view/hub_tavern_figure.gdshader"
const FRAME_S: float = 1.0 / 72.0
const SEAT: Vector3 = Vector3.ZERO
## The most a foot may move over the floor while it is down.
const SLIP_M: float = 0.02


func _crowd(count: int, changed: Dictionary = {}) -> HubTavernCrowd:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
	(data["motion"] as Dictionary).merge(changed, true)
	var crowd: HubTavernCrowd = HubTavernCrowd.build(HubRoomSpec.load_shipped(), HubRoom.LAYER_BIT,
		HubTavernCrowdSpec.parse(JSON.stringify(data)))
	var roles: Array[String] = []
	var ranks: Array[int] = []
	for i: int in count:
		roles.append(ROLES[i % ROLES.size()])
		ranks.append(i % 5)
	crowd.seat(roles, ranks)
	crowd.settle()
	return crowd


## Where the foot at `side` of miner `i` is on the floor, from what his instance is given.
func _foot_at(crowd: HubTavernCrowd, i: int, side: int, gait: int) -> Vector3:
	var foot: Vector2 = HubTavernGait.foot(HubTavernGait.leg(HubTavernGait.phase_of(gait), side),
		HubTavernGait.pace_of(gait), crowd.spec.motion)
	return crowd.transforms[i] * Vector3(0.09 * float(side), foot.y, -foot.x)


## The instances' own numbers, read back as the shader reads them, while the hall
## walks: from the moment a foot comes down to when it lifts it stays in place.
## A walker who turns swings his feet with him, and one who sets off or stops draws
## them together, so those steps are left out.
func test_a_planted_foot_stays_where_it_was_put_down() -> String:
	var crowd: HubTavernCrowd = _crowd(60)
	var down_at: Dictionary[Vector2i, Transform3D] = {}
	var steps: int = 0
	var worst: float = 0.0
	for frame: int in roundi(180.0 / FRAME_S):
		crowd.advance(FRAME_S, SEAT)
		for walker: HubTavernWalker in crowd.walkers.list:
			var gait: int = HubTavernBadges.gait_of(crowd.customs[walker.home].a)
			for side: int in [-1, 1]:
				var key: Vector2i = Vector2i(walker.home, side)
				if minf(walker.pace, walker.was_pace) < 1.0 \
						or not HubTavernGait.is_down(HubTavernGait.leg(HubTavernGait.phase_of(gait), side), crowd.spec.motion):
					down_at.erase(key)
					continue
				var now: Transform3D = Transform3D(crowd.transforms[walker.home].basis, _foot_at(crowd, walker.home, side, gait))
				if not down_at.has(key) or not down_at[key].basis.is_equal_approx(now.basis):
					down_at[key] = now
					steps += 1
				worst = maxf(worst, down_at[key].origin.distance_to(now.origin))
	crowd.free()
	if steps < 100:
		return "only %d steps were taken, so it proves little" % steps
	return "" if worst < SLIP_M else "a planted foot slid %.3f m" % worst


func test_the_stride_fits_the_walking_speed() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var strides_a_second: float = float(spec.standing["walk_speed_m_s"]) / spec.motion.stride
	if strides_a_second < 0.5 or strides_a_second > 1.0:
		return "he takes %.2f strides a second: people take 0.5 to 1 at a walk" % strides_a_second
	return ""


## Round the whole stride: no foot jumps or goes under the floor, every knee
## bends forward, and a leg is never drawn much longer than it is.
func test_the_legs_stay_whole_round_the_stride() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var shin: float = spec.hip - spec.thigh
	var before: Vector2 = HubTavernGait.foot(0.0, 1.0, spec.motion)
	if before != Vector2.ZERO or HubTavernGait.dip(0.0, 1.0, spec.motion) != 0.0:
		return "a stride does not start from standing: the foot is at %s" % before
	for i: int in range(1, 1001):
		var phase: float = float(i) / 1000.0
		var foot: Vector2 = HubTavernGait.foot(fposmod(phase, 1.0), 1.0, spec.motion)
		if foot.distance_to(before) > 0.01 or foot.y < 0.0:
			return "at %.3f the foot goes from %s to %s" % [phase, before, foot]
		before = foot
		var hip: Vector2 = Vector2(0.0, spec.hip - HubTavernGait.dip(phase, 1.0, spec.motion))
		var reach: float = hip.distance_to(foot)
		if reach > spec.hip * 1.05:
			return "at %.3f the leg is stretched to %.3f m" % [phase, reach]
		var knee: Vector2 = HubTavernGait.knee(hip, foot, spec.thigh, shin)
		var straight: Vector2 = hip.lerp(foot, knee.distance_to(hip) / reach)
		if knee.x < straight.x - 0.0001:
			return "at %.3f the knee bends backwards" % phase
		if reach < spec.hip and (not is_equal_approx(knee.distance_to(hip), spec.thigh) or not is_equal_approx(knee.distance_to(foot), shin)):
			return "at %.3f the knee is %.3f and %.3f m from hip and foot" % [phase, knee.distance_to(hip), knee.distance_to(foot)]
	return ""


func test_a_walker_starts_and_ends_with_his_feet_together() -> String:
	var crowd: HubTavernCrowd = _crowd(60)
	var problem: String = ""
	var ended: int = 0
	var was: Dictionary[int, float] = {}
	for frame: int in roundi(120.0 / FRAME_S):
		crowd.advance(FRAME_S, SEAT)
		for walker: HubTavernWalker in crowd.walkers.list:
			if walker.pace == 0.0 and was.get(walker.home, 0.0) > 0.0:
				ended += 1
			was[walker.home] = walker.pace
			if walker.pace == 0.0 and absf(walker.phase * 2.0 - roundf(walker.phase * 2.0)) > 0.01:
				problem = "walker %d stands at %.3f of his stride" % [walker.home, walker.phase]
			if not walker.walking and walker.pace == 0.0 and walker.was_pace == 0.0 \
					and HubTavernBadges.gait_of(crowd.customs[walker.home].a) != 0:
				problem = "walker %d strides on the spot" % walker.home
	crowd.free()
	return problem if problem != "" or ended > 5 else "only %d walks ended" % ended


## Through the 32-bit float the instance holds, and beside every moment and stride.
func test_role_badge_rank_and_seat_come_out_of_the_packed_number() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var strides: Array[int] = [0, 1, 7, 8 * 100 + 3, HubTavernGait.CODES - 1]
	for role: String in spec.badges.order + ["unknown_role"]:
		for rank: int in spec.ranks.bars.size() + 1:
			for moment: int in HubTavernBadges.MOMENTS:
				for seat: float in [0.0, 0.45, 0.72, 1.0]:
					for gait: int in strides if seat == 0.0 else [0]:
						var custom: Color = spec.custom(role, seat, rank, moment, gait)
						var read: Array = [HubTavernBadges.badge_of(custom.a), HubTavernBadges.rank_of(custom.a),
							HubTavernBadges.moment_of(custom.a), HubTavernBadges.gait_of(custom.a)]
						if read != [spec.badges.number(role), rank, moment, gait] \
								or absf(HubTavernBadges.seat_of(custom.a) - seat) > 0.0002 \
								or not Color(custom.r, custom.g, custom.b).is_equal_approx(spec.role_color(role)):
							return "%s of rank %d, moment %d, seat %.2f and stride %d reads %s and seat %.4f" % [
								role, rank, moment, seat, gait, read, HubTavernBadges.seat_of(custom.a)]
	for phase: float in [0.0, 0.25, 0.999, 7.5]:
		var code: int = HubTavernGait.code(phase, 1.0)
		var off: float = absf(angle_difference(HubTavernGait.phase_of(code) * TAU, phase * TAU)) / TAU
		if off > 0.003 or HubTavernGait.pace_of(code) != 1.0 or HubTavernGait.code(phase, 0.0) != 0:
			return "phase %.3f comes back as %.3f" % [phase, HubTavernGait.phase_of(code)]
	return ""


## The shader reads the number with the same sizes as `pack` writes it, and has
## every number of the file.
func test_the_shader_reads_what_is_packed_and_is_told_the_file() -> String:
	var shader: String = FileAccess.get_file_as_string(FIGURE_SHADER)
	for line: String in ["floor(0.5 - seat * %.1f)" % HubTavernBadges.GAIT_STRIDE,
			"floor(gait / %.1f) / %.1f" % [HubTavernGait.PACES, HubTavernGait.PHASES],
			"mod(gait, %.1f) / %.1f" % [HubTavernGait.PACES, HubTavernGait.PACES - 1], "uniform float clock"]:
		if not shader.contains(line):
			return "the figure shader lacks \"%s\"" % line
	var crowd: HubTavernCrowd = _crowd(4)
	var material: ShaderMaterial = crowd.material_override as ShaderMaterial
	var still: ShaderMaterial = HubTavernFigureMesh.material(crowd.spec)
	var problem: String = ""
	if int(material.get_shader_parameter("moment_stride")) != HubTavernBadges.MOMENT_STRIDE:
		problem = "the material is not told the moments' stride"
	for uniform_name: String in crowd.spec.motion.uniforms:
		if not shader.contains("uniform float %s " % uniform_name):
			problem = "the figure shader has no %s" % uniform_name
		elif material.get_shader_parameter(uniform_name) != crowd.spec.motion.uniforms[uniform_name]:
			problem = "the crowd's material is not told %s" % uniform_name
		elif still.get_shader_parameter(uniform_name) != null:
			problem = "a figure outside the tavern is told %s" % uniform_name
	for cycles: String in ["sway_cycles", "look_cycles"]:
		var told: float = crowd.spec.motion.uniforms[cycles]
		if told < 1.0 or told != roundf(told):
			problem = "%s is %s: the clock's wrap would show" % [cycles, told]
	crowd.free()
	return problem


## Shifting weight and looking about is one number for the crowd: no instance of a
## miner who only stands is written, nor is a walker while he stands.
func test_standing_miners_cost_no_write_and_the_crowd_two_draw_calls() -> String:
	var crowd: HubTavernCrowd = _crowd(300)
	var looks: PackedColorArray = crowd.customs.duplicate()
	var written: int = crowd.writes.written_total
	var problem: String = ""
	for frame: int in roundi(60.0 / FRAME_S):
		var moving: int = 0
		var was: float = crowd.clock
		var moved: int = crowd.advance(FRAME_S, SEAT)
		for walker: HubTavernWalker in crowd.walkers.list:
			moving += 1 if walker.walking or walker.pace > 0.0 or walker.was_pace > 0.0 or walker.yaw != walker.was_yaw \
				or walker.at != walker.was_at else 0
		# One who stopped in this very tick is drawn at his end once more.
		if moved > moving + crowd.walkers.list.size() and problem == "":
			problem = "%d instances written for %d who move" % [moved, moving]
		if crowd.clock == was:
			problem = "the figures' clock stands still"
	for i: int in crowd.shown():
		if problem == "" and not crowd.walkers.list.any(func(walker: HubTavernWalker) -> bool: return walker.home == i) \
				and (crowd.customs[i] != looks[i] or crowd.transforms[i] != crowd.placed(i)):
			problem = "standing miner %d was changed" % i
	if problem == "" and crowd.draw_calls() != 2:
		problem = "the crowd takes %d draw calls" % crowd.draw_calls()
	# The only other writes are the swaps of the walkers who became full figures.
	if problem == "" and crowd.writes.written_total - written > 2 * crowd.walkers.list.size():
		problem = "%d instances written besides the walkers'" % (crowd.writes.written_total - written)
	crowd.free()
	return problem


func test_no_two_of_a_group_share_a_moment() -> String:
	var crowd: HubTavernCrowd = _crowd(0)
	var seen: Dictionary[Vector2i, bool] = {}
	var problem: String = ""
	for i: int in crowd.places.size():
		var key: Vector2i = Vector2i(int(crowd.places[i]["group"]), crowd.moments[i])
		if seen.has(key):
			problem = "two of group %d move in step" % key.x
		seen[key] = true
	crowd.free()
	return problem


func test_all_movement_at_zero_is_the_hall_of_before() -> String:
	var crowd: HubTavernCrowd = _crowd(60, {"stride_m": 0, "sway_m": 0, "look_deg": 0})
	var looks: PackedColorArray = crowd.customs.duplicate()
	for frame: int in roundi(60.0 / FRAME_S):
		crowd.advance(FRAME_S, SEAT)
	var problem: String = "" if crowd.walkers.left.count(1) > 0 else "nobody walked"
	if crowd.customs != looks:
		problem = "a miner strides"
	elif crowd.clock != 0.0:
		problem = "the clock runs for nothing"
	crowd.free()
	return problem


func test_bad_numbers_are_refused_with_the_field_named() -> String:
	var cases: Dictionary[String, Variant] = {"stride_m": -1, "stride_down": 1.0, "stride_ease_s": 0, "arm_swing_deg": "wide",
		"sway_m": 1, "sway_s": 0, "look_deg": 180, "look_s": 0}
	for key: String in cases:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
		data["motion"][key] = cases[key]
		var error: String = HubTavernCrowdSpec.parse(JSON.stringify(data)).error
		if not error.contains("motion.%s" % key):
			return "%s %s gave \"%s\"" % [key, cases[key], error]
	return ""
