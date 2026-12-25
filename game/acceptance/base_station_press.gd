class_name BaseStationPress
extends RefCounted

## What the `base_station_frames` work presses in each of its moments (#1537,
## #1568, #1771), split from `BaseStationFrames` to keep that file short
## (#1818, #2031). It reads the hub and its text and changes nothing; `fly`
## flies the work's press through the scene, as the pilot would.
##
## The stick chooses stations only on comfort preset 1; on presets 2 to 4 it
## walks the pilot (#1774), and the work could only press on until the step's
## time limit (#1863). `unable` and `stuck` say so at once instead.


## The press of `moment` (a `BaseStationFrames` moment) at station `station`:
## {"stick": Vector2, "buttons": Dictionary}.
static func of(moment: String, hub: HubWiring, station: String) -> Dictionary:
	var stick: Vector2 = Vector2.ZERO
	var buttons: Dictionary = {}
	match moment:
		BaseStationFrames.CHOOSE:
			if hub.stations.highlighted_id() != station:
				stick = AcceptanceCraftAndFitCheck.STICK_RIGHT
		BaseStationFrames.OPEN, BaseStationFrames.BUILD:
			buttons = AcceptanceCraftAndFitCheck.A
		BaseStationFrames.STEP:
			stick = step_stick(hub.text)
		BaseStationFrames.CLOSE:
			stick = AcceptanceCraftAndFitCheck.STICK_LEFT
	return {"stick": stick, "buttons": buttons}


## Why the work cannot press its way through `hub`'s stations, or "".
static func unable(hub: HubWiring) -> String:
	if hub.walking == null or not hub.walking.free_for(hub.hop):
		return ""
	return "comfort preset %d walks the pilot on the stick this step chooses stations with; give the step \"preset\": 1" \
		% hub.walking.preset()


## Why `repeats` presses in a row of `moment` at station `station` moved
## nothing on, or "": the stick went round every station without reaching it,
## or stick left flipped back further than the Workbench has pages and still
## did not leave.
static func stuck(moment: String, repeats: int, hub: HubWiring, station: String) -> String:
	if moment == BaseStationFrames.CHOOSE and repeats > hub.stations.ids.size():
		return "the stick did not choose %s: %s stays highlighted" % [station, hub.stations.highlighted_id()]
	if moment == BaseStationFrames.CLOSE and repeats > HubStationSelect.FLIPS_MOST:
		return "stick left %d times did not leave %s" % [repeats, station]
	return ""


## The stick of a `step`: down a station's rows, but on the Workbench, whose
## stick flips pages and whose up and down do nothing (#1771), right to the
## tree's next branch. It stops before the Parts Locker: after the `build`
## its counts are new words no walk at the opening could draw ahead
## (`locker_look` checks the Locker).
static func step_stick(text: HubText) -> Vector2:
	if not text.flips_pages():
		return AcceptanceCraftAndFitCheck.STICK_DOWN
	var pages: Array[Dictionary] = HubBenchPages.pages(text.model)
	var next: int = text.page_shown() + 1
	if next >= pages.size() or pages[next]["face"] != HubLocker.TREE:
		return Vector2.ZERO
	return AcceptanceCraftAndFitCheck.STICK_RIGHT


## The upgrade the selected row of `text` builds at station `station` when it
## is the Workbench and the upgrade can be built now; "" otherwise.
static func buildable(text: HubText, station: String) -> String:
	if station != HubCraftTree.STATION:
		return ""
	var action: Dictionary = text.selected()
	if str(action.get("action", "")) != HubText.ACTION_CRAFT:
		return ""
	var id: String = action["id"]
	return id if HubCraftTree.state(text.model, id) == HubCraftTree.READY else ""


## Whether the screen of `station`, in `moment`, has stopped moving.
static func settled(moment: String, hub: HubWiring, station: String) -> bool:
	var screen: HubStationScreen = hub.stations.screen(station)
	if screen == null:
		return true  # The hangar door's wall does not move (#2753).
	match moment:
		BaseStationFrames.OPEN:
			return screen.focus() >= 1.0
		BaseStationFrames.CLOSE:
			# Still in use after a page flipped back or a step back to the ship: press again (#1863).
			return hub.stations.in_use != "" or screen.focus() <= 0.0 or screen.stays_open
		BaseStationFrames.BUILD:
			var view: HubTreeView = hub.stations.tree_view(station)
			return view == null or not view.moment.running()
	return true


## One frame of `main`'s scene with `buttons` and `stick` held. In the scene tree
## the stations move their screens themselves; outside it (the unit tests) they
## are moved here, so a screen still comes forward.
static func fly(main: Node, hub: HubWiring, buttons: Dictionary, stick: Vector2) -> void:
	AcceptanceCraftAndFitCheck._frame(main, buttons, stick)
	if not hub.stations.is_inside_tree():
		hub.stations.advance(BaseStationFrames.FRAME)
