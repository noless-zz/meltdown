class_name HubLogFigures
extends RefCounted

## The Logbook as pictures (#1558, part of playtest #1539, CRW-2, ARC-4; the
## owner: "icon and graphics should be bigger design than text"). Each
## lifetime counter is a gauge: its own icon from the `logbook` icon group, the
## number beside it and one short caption ("Won"). A counter that is a part of
## another (a won run of all runs, `log_bars`) also gets a bar of that whole.
## Only the selected counter is said in words, on the station template's card:
## its row ("Won 2") and, for a part, how much of the whole it is ("2 of 8
## runs"); while every counter is 0 the card says how to fill the logbook.
##
## Data only: `xr/` lays the gauges on the template's picture side and draws
## them. Reads the model and changes nothing (MP-2).

const GAUGE: String = "gauge"
const ICON_GROUP: String = "logbook"


## One gauge per `ProfileStats` counter, in the rows' order. Each is {"type":
## "gauge", "id", "selected", "icon", "figure", "caption", "fill" (0..1, or
## -1.0 for no bar), "column", "columns", "at"}, placed in `tile_columns`
## columns from `top_y_m`; `xr/` replaces that with the template's picture side.
static func figures(model: HubModel, chosen: String) -> Array[Dictionary]:
	var layout: HubBoardLayout = model.config.boards
	var counters: Dictionary = model.stats()
	var out: Array[Dictionary] = []
	for i: int in ProfileStats.KEYS.size():
		var key: String = ProfileStats.KEYS[i]
		var id: String = HubBoard.STATS_PREFIX + key
		var line: int = i / layout.tile_columns
		out.append({"type": GAUGE, "id": id, "selected": id == chosen, "icon": {"group": ICON_GROUP, "id": key},
			"figure": str(int(counters.get(key, 0))), "caption": layout.log_captions[key], "fill": fill(model, key),
			"column": i % layout.tile_columns, "columns": layout.tile_columns,
			"at": Vector2(0.0, layout.top_y_m - layout.tile_height_m * (float(line) + 0.5))})
	return out


## How much of its whole counter `key` is, 0..1; -1.0 when it is no part.
static func fill(model: HubModel, key: String) -> float:
	var layout: HubBoardLayout = model.config.boards
	if not layout.log_bars.has(key):
		return -1.0
	var counters: Dictionary = model.stats()
	var whole: int = int(counters.get(layout.log_bars[key], 0))
	return clampf(float(counters.get(key, 0)) / float(whole), 0.0, 1.0) if whole > 0 else 0.0


## The template card for the selected counter (`chosen`, a gauge's id): its
## row words and, for a part of a whole, "2 of 8 runs"; while every counter is
## 0, also the empty logbook's note. {} when `chosen` is no counter.
static func card(model: HubModel, chosen: String) -> Dictionary:
	var key: String = chosen.trim_prefix(HubBoard.STATS_PREFIX)
	if not chosen.begins_with(HubBoard.STATS_PREFIX) or not ProfileStats.KEYS.has(key):
		return {}
	var words: HubWords = model.config.words
	var count: int = int(model.stats().get(key, 0))
	var numbers: Array[String] = []
	if part_text(model, key) != "":
		numbers.append(part_text(model, key))
	if empty(model):
		numbers.append(words.row("stats_empty"))
	return {"id": chosen, "name": words.row(HubWords.STATS_ROW_PREFIX + key, {"count": count}), "numbers": numbers,
		"costs": [], "needs_text": "", "have_text": "", "state": "", "status": "", "can_craft": false}


## The Logbook as one static billboard on the base's wall (#1773, part 6 of
## #1757; the owner: "Same log can be a static big billboard on wall with all
## info"): {"kind": "log_billboard", "title", "items", "note"}. `items` are
## every counter's gauge as `figures` gives them, none selected, each with
## `part`, the words a card gave only to the selected one ("2 of 8 runs", or
## ""); `note` is the empty logbook's words while every counter is 0, else "".
## Nothing on it is selected, scrolled or pressed.
static func billboard(model: HubModel) -> Dictionary:
	var items: Array[Dictionary] = figures(model, "")
	for item: Dictionary in items:
		item["part"] = part_text(model, str(item["id"]).trim_prefix(HubBoard.STATS_PREFIX))
	return {"kind": "log_billboard", "title": model.page_title(HubConfig.STATS), "items": items,
		"note": model.config.words.row("stats_empty") if empty(model) else ""}


## "2 of 8 runs" for counter `key` that is a part of another, else "".
static func part_text(model: HubModel, key: String) -> String:
	var layout: HubBoardLayout = model.config.boards
	if not layout.log_bars.has(key):
		return ""
	var counters: Dictionary = model.stats()
	return model.config.words.row("stats_part", {"count": int(counters.get(key, 0)),
		"amount": int(counters.get(layout.log_bars[key], 0))})


## Whether every counter is 0.
static func empty(model: HubModel) -> bool:
	var counters: Dictionary = model.stats()
	return ProfileStats.KEYS.all(func(each: String) -> bool: return int(counters.get(each, 0)) == 0)
