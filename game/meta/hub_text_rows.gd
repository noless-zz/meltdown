class_name HubTextRows
extends RefCounted

## Which rows a `HubText` lists and which of them a screen shows (CRW-2, #1300),
## split from it to keep that file short (#1818). The rows come from the page
## (`HubStationPages.page_rows`) or the station in use (`HubTextKeep.rows`);
## the window over them is `HubWindow`'s. A screen shows at most
## `HubText.rows_shown()` rows, from `first_shown()`, scrolled so the selected
## row stays in view, and a row's longer explanation (`note()`) only while it
## is selected.


## Every row of `text`'s current page or station: `text`, `action`, whether it
## is `selectable`, and on some Fitting Bay rows a `group`.
## A Workbench upgrade's detail rows (`detail_of`) show only under the selected
## upgrade (#1300); they cannot be selected, so hiding them moves no selection.
## A row with no action id may own detail rows by its `owns` key (#1357).
static func listed(text: HubText) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	if text.station == "":
		all = HubStationPages.page_rows(text.model, text.page_id())
	elif HubOutside.is_outside(text.station):
		all = HubOutside.rows(text)  # Read afresh: the lobby and the network change on their own (#2297).
	else:
		all = text.keep.rows(text.model, text.station, text.fit_slot, text.shows_locker())
	if text.station == HubCraftTree.STATION and not text.keep.stale_nodes.is_empty() and not text.shows_locker():
		all = HubKeepRenew.fresh_near(text.keep, text.model, all, text.row, text.rows_shown() - 1)  # Nothing shown is stale (#1993).
	var kept: bool = text.station != "" and not HubOutside.is_outside(text.station)
	if kept and text.keep.listed_from(all, text.row) != null:
		return text.keep.listed_from(all, text.row)  # A step asks many times (#2405).
	var owner: String = ""
	var selectable: int = 0
	for entry: Dictionary in all:
		if entry["selectable"]:
			if selectable == text.row:
				owner = str(entry.get("owns", (entry["action"] as Dictionary).get("id", "")))
			selectable += 1
	var out: Array[Dictionary] = all.filter(func(entry: Dictionary) -> bool: return str(entry.get("detail_of", owner)) == owner)
	if kept:
		text.keep.keep_listed(all, text.row, out)
	return out


## Indexes into `rows` of the selectable rows.
static func selectable(rows: Array[Dictionary]) -> Array[int]:
	var out: Array[int] = []
	for i: int in rows.size():
		if rows[i]["selectable"]:
			out.append(i)
	return out


## The first row `text` shows so the selected row is in view and, as far as the
## window allows, the detail rows under it, so a fit's before and after is seen
## with it (#1357).
## Not worked out again while the rows listed, the selection and the top are
## as it left them (#2509): a step scrolls as it moves and as it is drawn.
static func scrolled_top(text: HubText) -> int:
	var listed: Array[Dictionary] = text.rows()
	if text.keep.scrolled_to(listed, text.row, text.top):
		return text.top
	var flags: Array[bool] = []
	for entry: Dictionary in text.rows():
		flags.append(bool(entry["selectable"]))
	var shown: int = text.rows_shown()
	var top: int = HubWindow.scrolled(text.top, text.selected_line() - 1, flags, shown)
	var last: int = HubWindow.selection_end(text.rows(), text.selected_line() - 1, shown)
	var out: int = last - shown + 1 if last >= top + shown else top
	text.keep.scrolled(listed, text.row, out)
	return out
