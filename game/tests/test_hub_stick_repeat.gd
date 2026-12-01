extends RefCounted

## The stick's pace on the home base stations (#1654, CRW-2, PLT-5, ARC-4): one
## push steps once; held, it steps again after the template's delay and then
## at its interval; a stick resting near the press point steps once; every
## station steps through the same stepper; and a template missing one of the
## pace keys is refused naming it.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const FRAME_S: float = 1.0 / 72.0  # The Quest 3's refresh rate.
const PACE_KEYS: Array[String] = ["repeat_delay_s", "repeat_interval_s", "stick_press", "stick_release"]


static func _template() -> Dictionary:
	return HubStationTemplate.load_file()


## The times, from the push, at which `frames` of `held` stepped.
static func _step_times(stepper: HubStickRepeat, frames: Array[Dictionary]) -> Array[float]:
	var times: Array[float] = []
	for i: int in frames.size():
		if i > 0:
			stepper.advance(FRAME_S)
		if stepper.read(frames[i]) != "":
			times.append(i * FRAME_S)
	return times


static func _held_for(seconds: float, held: Dictionary) -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	for i: int in int(seconds / FRAME_S + 0.5):
		frames.append(held)
	return frames


## When a stick held fully for `seconds` steps, from the template's pace.
static func _expected(template: Dictionary, seconds: float) -> Array[float]:
	var times: Array[float] = [0.0]
	var at: float = float(template["repeat_delay_s"])
	while at < seconds - FRAME_S * 0.5:
		times.append(at)
		at += float(template["repeat_interval_s"])
	return times


static func _close(got: Array[float], want: Array[float]) -> bool:
	if got.size() != want.size():
		return false
	for i: int in got.size():
		if absf(got[i] - want[i]) > FRAME_S + 0.0001:
			return false
	return true


func test_a_held_stick_steps_on_the_push_after_the_delay_then_at_the_interval() -> String:
	var template: Dictionary = _template()
	var want: Array[float] = _expected(template, 1.0)
	if float(template["repeat_delay_s"]) == 0.45 and float(template["repeat_interval_s"]) == 0.2 and want.size() != 4:
		return "with 0.45 and 0.2 a second's hold should step 4 times, the sum says %s" % [want]
	for held: Dictionary in [{DevMenuModel.DOWN: true}, {HubStickRepeat.STICK_KEY: Vector2(0.0, -1.0)}]:
		var got: Array[float] = _step_times(HubStickRepeat.new(template), _held_for(1.0, held))
		if not _close(got, want):
			return "%s held 1 s stepped at %s, want %s" % [held, got, want]
	return ""


func test_a_short_push_moves_exactly_one() -> String:
	for held: Dictionary in [{DevMenuModel.RIGHT: true}, {HubStickRepeat.STICK_KEY: Vector2(1.0, 0.0)}]:
		var frames: Array[Dictionary] = _held_for(0.3, held)
		frames.append_array(_held_for(0.2, {}))
		var got: Array[float] = _step_times(HubStickRepeat.new(_template()), frames)
		if got.size() != 1:
			return "a 0.3 s push of %s stepped %d times" % [held, got.size()]
	return ""


func test_two_pushes_step_twice() -> String:
	var frames: Array[Dictionary] = _held_for(0.1, {DevMenuModel.UP: true})
	frames.append_array(_held_for(0.1, {}))
	frames.append_array(_held_for(0.1, {DevMenuModel.UP: true}))
	var got: Array[float] = _step_times(HubStickRepeat.new(_template()), frames)
	return "" if got.size() == 2 else "two pushes stepped %d times" % got.size()


func test_a_stick_wobbling_near_the_press_point_moves_at_most_one() -> String:
	var frames: Array[Dictionary] = []
	for i: int in int(0.4 / FRAME_S):
		frames.append({HubStickRepeat.STICK_KEY: Vector2(0.55 if i % 2 == 0 else 0.65, 0.0)})
	var got: Array[float] = _step_times(HubStickRepeat.new(_template()), frames)
	if got.size() > 1:
		return "a stick wobbling between 0.55 and 0.65 stepped %d times" % got.size()
	var bare: Array[float] = _step_times(HubStickRepeat.new(_template()),
		_held_for(0.4, {HubStickRepeat.STICK_KEY: Vector2(0.55, 0.0)}))
	return "" if bare.is_empty() else "a stick resting at 0.55, under the press point, stepped"


func test_a_confirms_once_and_never_repeats() -> String:
	var stepper: HubStickRepeat = HubStickRepeat.new(_template())
	var count: int = 0
	for held: Dictionary in _held_for(1.0, {DevMenuModel.CONFIRM: true}):
		stepper.advance(FRAME_S)
		if stepper.read(held) == DevMenuModel.CONFIRM:
			count += 1
	return "" if count == 1 else "A held 1 s confirmed %d times" % count


func test_a_hold_that_was_not_repeatable_never_repeats_and_an_opening_hold_waits() -> String:
	var stepper: HubStickRepeat = HubStickRepeat.new(_template())
	var steps: int = 0
	for held: Dictionary in _held_for(1.0, {DevMenuModel.LEFT: true}):
		stepper.advance(FRAME_S)
		if stepper.read(held, [DevMenuModel.UP, DevMenuModel.DOWN]) != "":
			steps += 1
	if steps != 1:
		return "stick left held 1 s, not repeatable, stepped %d times" % steps
	stepper.hold_all()
	if stepper.read({DevMenuModel.LEFT: true}) != "":
		return "a stick held as the base opened stepped"
	stepper.read({})
	return "" if stepper.read({DevMenuModel.LEFT: true}) == DevMenuModel.LEFT else "the push after letting go did not step"


func test_every_station_steps_through_the_same_stepper_at_one_pace() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Stations._rich_profile()))
	var want: int = _expected(_template(), 1.0).size()
	var result: String = ""
	if _held_steps(stations, DevMenuModel.RIGHT) != want:
		result = "choosing a station, stick right held 1 s did not step %d times" % want
	for id: String in Stations.ORDER:
		if result != "":
			break
		Stations._use(stations, id)
		var stepper: HubStickRepeat = stations.stepper
		var steps: int = _held_steps(stations, DevMenuModel.DOWN)
		if stations.stepper != stepper or steps != want:
			result = "on %s, stick down held 1 s stepped %d times, want %d" % [id, steps, want]
	Stations._free(stations)
	return result


## How many frames of a one second hold of `action` stepped on `stations`.
static func _held_steps(stations: HubStations, action: String) -> int:
	stations.update({})
	var steps: int = 0
	for held: Dictionary in _held_for(1.0, {action: true}):
		stations.update(held)
		if stations.last_acted == action:
			steps += 1
		stations.advance(FRAME_S)
	stations.update({})
	return steps


func test_a_template_missing_a_pace_key_is_refused_naming_it() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubStationTemplate.DEFAULT_FILE))
	for key: String in PACE_KEYS:
		if not good.has(key):
			return "the shipped template has no %s" % key
		var missing: Dictionary = good.duplicate(true)
		missing.erase(key)
		if not str(HubStationTemplate.parse(JSON.stringify(missing)).get("error", "")).contains(key):
			return "a template without %s was accepted" % key
	var resting: Dictionary = good.duplicate(true)
	resting["stick_release"] = resting["stick_press"]
	if not str(HubStationTemplate.parse(JSON.stringify(resting)).get("error", "")).contains("stick_release"):
		return "a release point at the press point was accepted"
	return ""
