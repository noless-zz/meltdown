extends RefCounted

## Pulses for firing and for the meltdown alarm (#1611, PLT-6, ARC-3, ARC-4).

const FRAME: float = 1.0 / 90.0


static func _spec() -> HapticsSpec:
	return HapticsSpec.load_file()


static func _bolt(owner: int, secondary_slot: int = -1) -> Projectile:
	var bolt: Projectile = Projectile.new(Vector3.ZERO, Vector3(0.0, 0.0, -40.0), owner, 30, 1.0)
	bolt.secondary_slot = secondary_slot
	return bolt


## A weapon cue on the shipped file, recording (hand, kind) for every pulse asked for.
static func _weapons(requests: Array[Array]) -> WeaponHaptics:
	var spec: HapticsSpec = _spec()
	var haptics: WeaponHaptics = WeaponHaptics.new(spec)
	haptics.request_hook = func(hand: String, pulse: Dictionary) -> void:
		for kind: String in HapticsSpec.KINDS:
			if spec.pulse_for(kind) == pulse:
				requests.append([hand, kind])
				return
		requests.append([hand, "?"])
	return haptics


func test_the_shipped_file_has_the_three_kinds_and_the_period() -> String:
	var spec: HapticsSpec = _spec()
	if spec.error != "":
		return "shipped file rejected: %s" % spec.error
	for kind: String in [HapticsSpec.PRIMARY_FIRE, HapticsSpec.SECONDARY_FIRE, HapticsSpec.MELTDOWN_ALARM]:
		var pulse: Dictionary = spec.pulse_for(kind)
		if pulse.is_empty() or not pulse["amplitude"] > 0.0 or not pulse["duration_s"] > 0.0:
			return "%s has %s" % [kind, pulse]
	if spec.pulse_for(HapticsSpec.PRIMARY_FIRE) == spec.pulse_for(HapticsSpec.SECONDARY_FIRE):
		return "primary and secondary fire feel the same"
	if not is_equal_approx(spec.alarm_period_s, 2.5):
		return "the alarm period is %s, not the walls' 2.5 s" % spec.alarm_period_s
	return ""


func test_strength_length_and_period_are_read_from_the_text() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HapticsSpec.DEFAULT_FILE))
	data["secondary_fire"] = {"amplitude": 0.9, "duration_s": 0.2, "frequency_hz": 80}
	data["meltdown_alarm_period_s"] = 4
	var spec: HapticsSpec = HapticsSpec.parse_json(JSON.stringify(data))
	if spec.error != "":
		return spec.error
	if spec.pulse_for(HapticsSpec.SECONDARY_FIRE) != {"amplitude": 0.9, "duration_s": 0.2, "frequency_hz": 80.0}:
		return "secondary_fire gave %s" % spec.pulse_for(HapticsSpec.SECONDARY_FIRE)
	if spec.alarm_period_s != 4.0:
		return "the period is %s" % spec.alarm_period_s
	for missing: String in ["primary_fire", "meltdown_alarm", "meltdown_alarm_period_s"]:
		var without: Dictionary = data.duplicate(true)
		without.erase(missing)
		var rejected: HapticsSpec = HapticsSpec.parse_json(JSON.stringify(without))
		if not rejected.error.contains("\"%s\"" % missing):
			return "a file without %s gave '%s'" % [missing, rejected.error]
	data["meltdown_alarm_period_s"] = 0.5
	if not HapticsSpec.parse_json(JSON.stringify(data)).error.contains("meltdown_alarm_period_s"):
		return "an alarm faster than one a second was accepted"
	return ""


func test_a_primary_volley_pulses_the_right_hand_once() -> String:
	var requests: Array[Array] = []
	var haptics: WeaponHaptics = _weapons(requests)
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	var left_gun: Projectile = _bolt(0)
	var right_gun: Projectile = _bolt(0)
	var fired: Array[String] = haptics.update([left_gun, right_gun] as Array[Projectile], 0, mapping, false, false)
	if fired != [HapticsSpec.PRIMARY_FIRE] or requests != [["right", HapticsSpec.PRIMARY_FIRE]]:
		return "two bolts of one volley gave %s, %s" % [fired, requests]
	requests.clear()
	haptics.update([left_gun, right_gun] as Array[Projectile], 0, mapping, false, false)
	if not requests.is_empty():
		return "bolts in flight pulsed again: %s" % [requests]
	haptics.update([left_gun, right_gun, _bolt(0)] as Array[Projectile], 0, mapping, false, false)
	if requests != [["right", HapticsSpec.PRIMARY_FIRE]]:
		return "the next volley gave %s" % [requests]
	return ""


func test_a_secondary_shot_pulses_the_left_hand() -> String:
	var requests: Array[Array] = []
	var haptics: WeaponHaptics = _weapons(requests)
	var fired: Array[String] = haptics.update([_bolt(0, 1), _bolt(0)] as Array[Projectile], 0,
		ThumbstickMapping.new(), false, false)
	if fired != [HapticsSpec.PRIMARY_FIRE, HapticsSpec.SECONDARY_FIRE]:
		return "fired %s" % [fired]
	if requests != [["right", HapticsSpec.PRIMARY_FIRE], ["left", HapticsSpec.SECONDARY_FIRE]]:
		return "asked for %s" % [requests]
	return ""


func test_left_handed_mode_moves_both_pulses_with_the_triggers() -> String:
	var requests: Array[Array] = []
	var haptics: WeaponHaptics = _weapons(requests)
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = true
	haptics.update([_bolt(0), _bolt(0, 0)] as Array[Projectile], 0, mapping, false, false)
	if requests != [["left", HapticsSpec.PRIMARY_FIRE], ["right", HapticsSpec.SECONDARY_FIRE]]:
		return "left-handed asked for %s" % [requests]
	return ""


func test_robot_and_other_ship_bolts_pulse_nothing() -> String:
	var requests: Array[Array] = []
	var haptics: WeaponHaptics = _weapons(requests)
	haptics.update([_bolt(Projectile.robot_owner(0)), _bolt(1), _bolt(1, 0)] as Array[Projectile], 0,
		ThumbstickMapping.new(), false, false)
	return "" if requests.is_empty() else "others' bolts gave %s" % [requests]


func test_nothing_pulses_while_the_menu_is_open_nor_after_it_closes() -> String:
	var requests: Array[Array] = []
	var haptics: WeaponHaptics = _weapons(requests)
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	var bolt: Projectile = _bolt(0)
	var fired: Array[String] = haptics.update([bolt] as Array[Projectile], 0, mapping, true, false)
	if not fired.is_empty() or not requests.is_empty():
		return "a held frame pulsed %s" % [requests]
	haptics.update([bolt] as Array[Projectile], 0, mapping, false, false)
	return "" if requests.is_empty() else "a bolt from the held frame pulsed after: %s" % [requests]


func test_no_spec_or_no_session_sends_nothing_and_fails_nothing() -> String:
	var hand: XRController3D = XRController3D.new()
	var requests: Array[Array] = []
	var haptics: WeaponHaptics = _weapons(requests)
	haptics.right_controller = hand
	haptics.update([_bolt(0)] as Array[Projectile], 0, ThumbstickMapping.new(), false, false)
	hand.free()
	if requests.size() != 1:
		return "the hook saw %s" % [requests]
	var none: WeaponHaptics = WeaponHaptics.new(null)
	if not none.update([_bolt(0)] as Array[Projectile], 0, ThumbstickMapping.new(), false, true).is_empty():
		return "a rejected file still pulsed"
	return ""


## Runs an alarm cue over `sounding` (one entry per tick) and returns the ticks it pulsed on.
static func _alarm_ticks(alarm: AlarmHaptics, sounding: Array[bool], held_from: int = -1, held_to: int = -1) -> Array[int]:
	var ticks: Array[int] = []
	for tick: int in sounding.size():
		var held: bool = tick >= held_from and tick < held_to
		if alarm.update(sounding[tick], tick, held, false):
			ticks.append(tick)
	return ticks


static func _sounding(silent_before: int, sounding_until: int, total: int) -> Array[bool]:
	var list: Array[bool] = []
	for tick: int in total:
		list.append(tick >= silent_before and tick < sounding_until)
	return list


func test_the_alarm_beats_both_hands_at_its_rate_and_stops_with_it() -> String:
	var spec: HapticsSpec = _spec()
	var alarm: AlarmHaptics = AlarmHaptics.new(spec)
	var hands: Array[String] = []
	alarm.request_hook = func(hand: String, pulse: Dictionary) -> void:
		if pulse == spec.pulse_for(HapticsSpec.MELTDOWN_ALARM):
			hands.append(hand)
	var period: int = alarm.period_ticks()
	if period != 150:
		return "2.5 s is %d ticks" % period
	# Silent for 10 ticks, sounds for three beats and a bit, then silent again.
	var ticks: Array[int] = _alarm_ticks(alarm, _sounding(10, 10 + period * 2 + 20, 10 + period * 4))
	if ticks != [10, 10 + period, 10 + period * 2]:
		return "beats on %s" % [ticks]
	if hands != ["left", "right", "left", "right", "left", "right"]:
		return "hands %s" % [hands]
	return ""


func test_alarm_beats_are_skipped_while_held_and_restart_with_the_alarm() -> String:
	var alarm: AlarmHaptics = AlarmHaptics.new(_spec())
	var period: int = alarm.period_ticks()
	var ticks: Array[int] = _alarm_ticks(alarm, _sounding(0, period * 3, period * 3), 0, period + 1)
	if ticks != [period * 2]:
		return "with the menu open over the first two beats it beat on %s" % [ticks]
	# A new alarm (a new level) starts its own beat at once.
	ticks = _alarm_ticks(AlarmHaptics.new(_spec()), _sounding(5, 8, 8))
	if ticks != [5]:
		return "a fresh alarm beat on %s" % [ticks]
	if AlarmHaptics.new(null).update(true, 0, false, true):
		return "a rejected file still pulsed"
	return ""


func test_the_alarm_sounds_only_while_the_meltdown_runs() -> String:
	var session: LocalSession = LocalSession.new()
	if HandHaptics.alarm_sounds(session):
		return "the tunnel, with no reactor, sounds the alarm"
	# The test owns this session; setting its reactor stands in for a shot that killed it.
	session.sim.reactor = ReactorState.new()
	if HandHaptics.alarm_sounds(session):
		return "a live reactor sounds the alarm"
	session.sim.reactor.destroyed = true
	if not HandHaptics.alarm_sounds(session):
		return "a dead reactor with the ship in the level is silent"
	session.sim.ships[0].escaped = true
	if HandHaptics.alarm_sounds(session):
		return "the alarm still sounds once the ship is out"
	return ""


func test_the_main_scene_pulses_the_firing_hand_and_leaves_the_ship_alone() -> String:
	var hashes: Array[int] = []
	var pulses: Array[Array] = []
	for with_haptics: bool in [true, false]:
		var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
		main.get_node("XRRig").call("build")
		main.call("_ready")
		var haptics: HandHaptics = main.get("boost_haptics")
		if with_haptics:
			haptics.weapons.request_hook = func(hand: String, pulse: Dictionary) -> void: pulses.append([hand, pulse])
		else:
			haptics.spec = null
		(main.get("input_source") as LatestInputSource).set_input(ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true))
		for frame: int in 36:
			main.call("advance_frame", FRAME)
		hashes.append((main.get("session") as LocalSession).sim.state_hash())
		main.free()
	if pulses.is_empty():
		return "0.4 s of fire pulsed nothing"
	var primary: Dictionary = _spec().pulse_for(HapticsSpec.PRIMARY_FIRE)
	for pulse: Array in pulses:
		if pulse != ["right", primary]:
			return "the scene asked for %s" % [pulse]
	if hashes[0] != hashes[1]:
		return "the pulses changed the simulation"
	return ""
