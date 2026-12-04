class_name BaseStationPress
extends RefCounted

## What the `base_station_frames` work presses in each of its moments (#1537,
## #1568, #1771), split from `BaseStationFrames` to keep that file short
## (#1818). It reads the hub and its text and changes nothing: the press is
## flown by the work, through the scene, as the pilot would.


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
