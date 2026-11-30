extends RefCounted

## In the real main scene the end screens' "return to base" prompt names the
## pointing hand's confirm button (#1573, PLT-5, RUN-7): A right-handed, X in
## left-handed mode, on a lost run and on a won run's escape. The scene runs
## headless, so after the flight each wiring is updated once more as the
## headset build updates it.

const EndScreens: GDScript = preload("res://tests/test_end_screen_wiring.gd")
const HANDS: Array[String] = [AimHand.RIGHT, AimHand.LEFT]


static func _base(hand: String) -> String:
	return "Press %s: return to base" % ("X" if hand == AimHand.LEFT else "A")


## One headset frame of the end screens, standing still.
static func _headset_frame(main: Node) -> void:
	var wiring: DestroyedWiring = main.get("destroyed")
	wiring.update(main.get("session"), 0.0, main.get("head_recentre"), true)


func test_a_lost_run_names_the_hands_button() -> String:
	for hand: String in HANDS:
		var runs: RefCounted = EndScreens.new()
		var main: Node = runs.call("_run_main", 1, {"cell_salts": 2})
		(main.get("mapping") as ThumbstickMapping).left_handed = hand == AimHand.LEFT
		(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
		runs.call("_fly", main, 5.0)
		_headset_frame(main)
		var shown: String = (main.get("destroyed") as DestroyedWiring).screen.prompt_text()
		runs.call("_done", main)
		if shown != _base(hand):
			return "%s-handed the destroyed screen reads '%s'" % [hand, shown]
	return ""


func test_a_won_run_names_the_hands_button() -> String:
	for hand: String in HANDS:
		var runs: RefCounted = EndScreens.new()
		var main: Node = runs.call("_run_main", 2, {"cell_salts": 1})
		(main.get("mapping") as ThumbstickMapping).left_handed = hand == AimHand.LEFT
		(main.get("session") as LocalSession).sim.ships[0].escaped = true
		runs.call("_fly", main, 5.0)
		_headset_frame(main)
		var shown: String = (main.get("destroyed") as DestroyedWiring).escape.screen.prompt_text()
		runs.call("_done", main)
		if shown != _base(hand):
			return "%s-handed the escape screen reads '%s'" % [hand, shown]
	return ""
