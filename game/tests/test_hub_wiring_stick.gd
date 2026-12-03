extends RefCounted

## The home base's stations get the aiming hand's analog stick through
## `HubWiring.read` (#1699, follow-up of #1654; CRW-2, PLT-5, ARC-4), so the
## stepper's release point below its press point applies in the game: a stick
## wobbling round the press point steps once, and a full push still steps once.

const Stations := preload("res://tests/test_hub_stations.gd")
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const FRAME_S: float = 1.0 / 60.0
const WOBBLE_FRAMES: int = 24  # 0.4 s, under the template's 0.45 s repeat delay.
const WOBBLE_HIGH: float = 0.65
const WOBBLE_LOW: float = 0.55


static func _open_hub() -> HubWiring:
	var hub: HubWiring = HubWiring.new()
	hub.panel = HubPanel.new()
	hub.text = Stations._hub(Stations._rich_profile())
	hub.stations = Stations._open(hub.text)
	hub.room = hub.stations.get_parent() as HubRoom
	return hub


static func _close_hub(hub: HubWiring) -> void:
	Stations._free(hub.stations)
	hub.panel.free()


static func _values(hand: String, stick: Vector2) -> Dictionary:
	var values: Dictionary = ControllerSampler.idle_values()
	values[AimHand.stick_name(hand)] = stick
	values["buttons"] = {}
	return values


## One frame as `main.gd` runs it: read, time passing, update. Returns 1 when the
## stations stepped right on this frame, else 0.
static func _frame(hub: HubWiring, stick_x: float) -> int:
	hub.read(_values(AimHand.RIGHT, Vector2(stick_x, 0.0)))
	hub.stations.advance(FRAME_S)
	hub.update(false, Transform3D.IDENTITY, FRAME_S)
	return 1 if hub.stations.last_acted == DevMenuModel.RIGHT else 0


func test_the_stations_get_the_aiming_hands_stick() -> String:
	var problem: String = ""
	for left_handed: bool in [false, true]:
		var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
		var mapping: ThumbstickMapping = ThumbstickMapping.new()
		mapping.left_handed = left_handed
		rig.set("mapping", mapping)
		var hub: HubWiring = HubWiring.new()
		hub.text = Stations._hub(Stations._rich_profile())
		hub.aiming.rig = rig
		var hand: String = AimHand.LEFT if left_handed else AimHand.RIGHT
		var values: Dictionary = _values(hand, Vector2(0.3, -0.62))
		values[AimHand.stick_name(AimHand.other(hand))] = Vector2(0.9, 0.9)
		hub.read(values)
		var actions: Dictionary = hub.get("_actions")
		var stick: Variant = actions.get(HubStickRepeat.STICK_KEY, null)
		if not (stick is Vector2) or stick != Vector2(0.3, -0.62):
			problem = "%s hand: the stations were handed stick %s" % [hand, str(stick)]
		elif not bool(actions.get(DevMenuModel.DOWN, false)):
			problem = "%s hand: the named actions are no longer handed on" % hand
		rig.free()
		if problem != "":
			return problem
	return ""


func test_a_wobbling_stick_steps_at_most_once_and_a_full_push_once() -> String:
	var hub: HubWiring = _open_hub()
	var problem: String = _check_wobble(hub)
	_close_hub(hub)
	return problem


static func _check_wobble(hub: HubWiring) -> String:
	if hub.stations.in_use != "":
		return "the base did not open choosing a station"
	var first: String = hub.stations.highlighted_id()
	var steps: int = 0
	for frame: int in WOBBLE_FRAMES:
		steps += _frame(hub, WOBBLE_HIGH if frame % 2 == 0 else WOBBLE_LOW)
	if steps > 1:
		return "a stick wobbling between %.2f and %.2f for 0.4 s stepped %d times" % [WOBBLE_LOW, WOBBLE_HIGH, steps]
	if steps != 1 or hub.stations.highlighted_id() == first:
		return "the wobble's first push past the press point did not step the stations"
	steps = 0
	for frame: int in 3:
		steps += _frame(hub, 0.0)
	if steps != 0:
		return "letting go stepped"
	for frame: int in 10:  # A sixth of a second: under the repeat delay.
		steps += _frame(hub, 1.0)
	steps += _frame(hub, 0.0)
	if steps != 1:
		return "a full push stepped %d times, not once" % steps
	return ""
