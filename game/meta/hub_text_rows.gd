class_name HubTextRows
extends RefCounted

## Which rows a `HubText` lists and which of them a screen shows (CRW-2, #1300),
## split from it to keep that file short (#1818). The rows come from the page
## (`HubStationPages.page_rows`, kept by `HubTextKeep.page_rows`) or the station
## in use (`HubTextKeep.rows`);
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
		all = text.keep.page_rows(text.model, text.page_id())  # Kept: they count the whole crew (#2584).
	elif HubOutside.is_outside(text.station):
		all = HubOutside.rows(text)  # Read afresh: the lobby and the network change on their own (#2297).
	else:
		all = text.keep.rows(text.model, text.station, text.fit_slot, text.shows_locker())
		if renew(text, 0):  # The filled tree shows the selected node's rows alone (#2509): that one is never stale (#1993).
			all = text.keep.rows(text.model, text.station, text.fit_slot, text.shows_locker())
	var kept: bool = text.station != "" and not HubOutside.is_outside(text.station)
	if kept and text.keep.listed_from(all, text.row) != null:
		return text.keep.listed_from(all, text.row)  # A step asks many times (#2405).
	var out: Array[Dictionary] = (text.keep.owners_of(all) if kept else HubRowOwners.new(all)).listed(text.row)
	if kept:
		text.keep.keep_listed(all, text.row, out)
	return out


## Reads afresh `text`'s Workbench nodes a build left stale within `reach`
## selectable rows of the selected one (`HubKeepRenew.fresh_near`, #1993);
## whether it read any.
static func renew(text: HubText, reach: int) -> bool:
	if text.station != HubCraftTree.STATION or text.keep.stale_nodes.is_empty() or text.shows_locker():
		return false
	var all: Array[Dictionary] = text.keep.rows(text.model, text.station, text.fit_slot, false)
	return not is_same(all, HubKeepRenew.fresh_near(text.keep, text.model, all, text.row, reach))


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
	for entry: Dictionary in listed:
		flags.append(entry["selectable"])
	var shown: int = text.rows_shown()
	var chosen: int = text.selected_line() - 1
	var top: int = HubWindow.scrolled(text.top, chosen, flags, shown)
	var last: int = HubWindow.selection_end(listed, chosen, shown)
	var out: int = last - shown + 1 if last >= top + shown else top
	text.keep.scrolled(listed, text.row, out)
	return out
