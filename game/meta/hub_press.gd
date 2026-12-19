class_name HubPress
extends RefCounted

## What A does to the hub text's selected row (`HubText.press`), split from
## `HubText` to keep that file short (#1771). Acts only through the
## `HubModel`, so it changes the profile and the fitting and nothing else
## (MP-2); a refused build gives the locked row's words instead of the tree's
## ids (#1317).


## Performs `action` (the selected row's) on `text`; the model's reason, or "".
static func act(text: HubText, action: Dictionary) -> String:
	var reason: String = ""
	match action.get("action", ""):
		HubFitBay.ACTION_SLOT:
			text.select_slot(action["slot"], "")
		HubText.ACTION_CRAFT:
			reason = text.model.craft(action["id"])
			if reason != "" and HubCraftRows.reason(text.model, action["id"]) != "":
				reason = HubCraftRows.reason(text.model, action["id"])  # Words, not the tree's ids.
		HubText.ACTION_FIT:
			reason = text.model.fit(action["slot"], action["id"])
		HubText.ACTION_MOVE:
			reason = text.model.move(action["slot"], action["id"])
		HubText.ACTION_STRIP:
			reason = text.model.strip()
		HubText.ACTION_FACE:
			text.show_on(str(action["face"]), "")  # On the switch, so A switches back.
		HubText.ACTION_LAUNCH_ASK:
			reason = text.model.launch_check()
			if reason == "":
				ask_launch(text)
		HubText.ACTION_LAUNCH:
			reason = launch(text)
		HubDoor.ACTION_FLY:
			reason = fly(text, action)
		HubText.ACTION_OUTSIDE:
			reason = HubOutside.press(text, action)  # The co-op station's own rows (#2297).
		HubText.ACTION_RESUME:
			var result: Variant = text.model.resume()
			if typeof(result) == TYPE_DICTIONARY:
				text.resumed = result
			else:
				reason = str(result)
	return reason


## Launch's press: the model's reason, or "" with the launch begun.
static func launch(text: HubText) -> String:
	var reason: String = text.model.launch_check()
	if reason == "":
		text.model.launch_asking = false
		text.launched = text.model.launch()
		text.model.first_mine.reveal()  # The door names the seed's shaft while it fades (#1920).
	return reason


## A door card's press (#2546): picks its shaft (Random picks none, so the
## run's seed takes one) and launches as Launch does; with a run waiting it
## only asks first, as Launch does (#1547), and the pick stands for the confirm.
## A refused press picks nothing, so Launch after it still flies the seed's.
static func fly(text: HubText, action: Dictionary) -> String:
	var reason: String = text.model.launch_check()
	if reason != "":
		return reason
	text.model.first_mine.choose(str(action.get("shaft", "")))
	if not text.model.run_waits() or text.model.launch_asking:
		return launch(text)
	ask_launch(text)
	return ""


## The first step of Launch while a run waits (#1547): the rows now ask whether
## to start a new run, and the selection goes to Resume, so a second press
## straight after the first resumes rather than scrapping the run.
static func ask_launch(text: HubText) -> void:
	text.model.launch_asking = true
	text.move(0)  # Reads the asking rows.
	var resume: Dictionary = {"action": HubText.ACTION_RESUME}
	text.row = 0
	while text.selected_line() > 0 and text.selected() != resume:
		text.row += 1
	if text.selected_line() < 0:
		text.row = 0
	text.move(0)
