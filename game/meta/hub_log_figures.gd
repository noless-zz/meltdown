class_name HubLogFigures
extends RefCounted

## The Logbook as pictures (#1558, part of playtest #1539, CRW-2, ARC-4; the
## owner: "icon and graphics should be bigger design than text"). Each
## lifetime counter is a gauge: its own icon from the `logbook` icon group, the
## number beside it and one short caption ("Won"). A counter that is a part of
## another (a won run of all runs, `log_bars`) also gets a bar of that whole.
## Since #1827 the gauges hang only on the wall billboard (`billboard`), each
## with its part of a whole in words ("2 of 8 runs"); the Logbook's console
## shows its title and nothing to select.
##
## Data only: `xr/` lays the gauges out and draws them. Reads the model and
## changes nothing (MP-2).

const GAUGE: String = "gauge"
const ICON_GROUP: String = "logbook"


## One gauge per `ProfileStats` counter, in the rows' order. Each is {"type":
## "gauge", "id", "selected", "icon", "figure", "caption", "fill" (0..1, or
## -1.0 for no bar), "column", "columns", "at"}, placed in `tile_columns`
## columns from `top_y_m`; `xr/` replaces that with the billboard's layout.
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
