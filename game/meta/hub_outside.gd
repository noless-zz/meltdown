class_name HubOutside
extends RefCounted

## Stations whose rows come from outside the meta layer (#2297, CRW-2): the
## base's Co-op station lists the lobby and the games heard on the network,
## which `meta/` may not read. Such a station is marked `outside` in
## `HubStationPages.STATIONS`, and the hub text holds an object for it in
## `HubText.outside`, by station id. The object has:
##
##     title() -> String          the station's title line
##     rows() -> Array[Dictionary]  {"text", "action": String, "enabled", "detail"?}
##     screen() -> String         which of its screens it shows
##     press(action: String) -> String   acts on a row's action; a reason, or ""
##
## and may have `sign_words() -> String`, what its sign in the room says (#3294),
## and `start_at() -> String`, the action of the row a screen it changed to starts on (#3337).
##
## Its rows become the hub text's rows here: a row's action is wrapped as
## {"action": "outside", "station", "do"}, so no outside row can ever be taken
## for a craft, a fit or the solo launch, and its "detail" is the row's note.
## The object is called by method name. Pressing one of its rows changes no
## model, profile or fitting (MP-2): only the object's own state.


## Whether station `id` takes its rows from outside.
static func is_outside(id: String) -> bool:
	return bool(HubStationPages.STATIONS.get(id, {}).get("outside", false))


## The object for `text`'s station in use, or null.
static func provider(text: HubTextState) -> Object:
	return text.outside.get(text.station, null) if is_outside(text.station) else null


## What station `id`'s object has its sign say; "" when it has no such words.
static func sign_words(text: HubTextState, id: String) -> String:
	var from: Object = text.outside.get(id, null) if is_outside(id) else null
	return str(from.call("sign_words")) if from != null and from.has_method("sign_words") else ""


## The screen the station in use shows now; "" with no object.
static func shown_screen(text: HubTextState) -> String:
	var from: Object = provider(text)
	return str(from.call("screen")) if from != null else ""


## The station in use's title line; "" with no object.
static func title(text: HubTextState) -> String:
	var from: Object = provider(text)
	return str(from.call("title")) if from != null else ""


## The station in use's rows, read afresh from its object; none with no object.
static func rows(text: HubTextState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var from: Object = provider(text)
	if from == null:
		return out
	for raw: Dictionary in from.call("rows"):
		var action: String = str(raw.get("action", ""))
		var enabled: bool = bool(raw.get("enabled", false)) and action != ""
		var row: Dictionary = {"text": str(raw.get("text", "")), "selectable": enabled,
			"action": {"action": HubTextState.ACTION_OUTSIDE, "station": text.station, "do": action} if enabled else {}}
		if str(raw.get("detail", "")) != "":
			row["note"] = str(raw["detail"])
		out.append(row)
	return out


## The station in use's drawing under its rows (the Co-op station's tiles,
## #2702), from its object's `drawing` with the selected row's action; {}
## when it draws none.
static func drawing(text: HubTextState, selected: String) -> Dictionary:
	var from: Object = provider(text)
	if from == null or not from.has_method("drawing"):
		return {}
	var drawn: Variant = from.call("drawing", selected)
	return drawn if drawn is Dictionary else {}


## Presses `action` (an outside row's) on its station's object; the object's
## reason, or "". When the object changed screens the selection goes to the
## new screen's first row, or to the one it came from (`start_at`).
static func press(text: HubText, action: Dictionary) -> String:
	var from: Object = text.outside.get(str(action.get("station", "")), null)
	if from == null:
		return ""
	var before: String = str(from.call("screen"))
	var reason: String = str(from.call("press", str(action.get("do", ""))))
	if str(from.call("screen")) != before:
		HubTextChoose.first_row(text)
		if from.has_method("start_at"):
			HubTextChoose.outside_row(text, str(from.call("start_at")))
	return reason

