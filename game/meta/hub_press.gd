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
		HubText.ACTION_LAUNCH:
			reason = text.model.launch_check()
			if reason == "":
				text.launched = text.model.launch()
		HubText.ACTION_RESUME:
			var result: Variant = text.model.resume()
			if typeof(result) == TYPE_DICTIONARY:
				text.resumed = result
			else:
				reason = str(result)
	return reason
