class_name HubTextKeep
extends RefCounted

## What the hub text keeps between stick steps (PRF-1, CRW-2): each station's
## rows (#1537), the Workbench tree's layout (#1568, `HubCraftTree.layout_of`)
## and the Workbench's pages (#1771, `HubBenchPages.pages`).
## A step asks for them many times and the model has not changed in between, so
## they are read again only after `forget`: a press that may change the model,
## or `move(0)` for a model changed from outside.
##
## The rows of every station, bay slot and Workbench face are kept side by
## side, not only the last ones: the home base's walk under its arrival fade
## reads them all (`HubStationKeep`), and opening a station afterwards only
## shows them. Reading the Workbench's afresh at its opening took 7 to 10 ms
## of script on the desktop and a 57 ms frame on the headset (#1863).
##
## A build from the Workbench's tree face (`HubKeepRenew.after_build`, #1993)
## is the one press that does not forget everything: in its frame only the built
## node's rows and caption and the layout's node states are read again (#2585);
## the rest is read on later frames, one node or set a frame (`renew_next`), or
## when it is next asked for. The selected node is never left stale (`fresh_near`).
##
## The walk under the arrival fade reads what a station's opening asks for
## ahead of it, a piece at a time (`read_ahead`, #2236): the Workbench's tree
## rows node by node, then its layout and pages. Read in one go at the
## Workbench's turn in the walk, they made the opening's longest frame (44 to
## 46 ms on the headset, 22 ms headless on the desktop). Each node's caption
## is read with its rows (#2509): worked out on its row step, it was about a
## sixth of that step.
##
## The pages' rows, shown while no station is in use, are kept the same way
## (`page_rows`, #2584): the Crew page's rows and the ship summary count the
## whole crew, and a frame back on the pages asked for them five or six times.
## With 1000 rescued miners that was 6 to 7 ms of script a time, headless on
## the desktop, so every station's close took 40 ms there and up to 116 ms on
## the headset.

const TREE_KEY: String = "craft||false"

## Each set of rows by station, bay slot and face; the values are `Array[Dictionary]`,
## kept untyped here so they are handed out as they were made, not copied.
var _rows: Dictionary = {}
## Each page's rows (`HubStationPages.page_rows`) by page id, kept as `_rows` are.
var _page_rows: Dictionary = {}
var _layout: Dictionary = {}
## The Workbench's pages (`HubBenchPages.pages`), or null before they are read.
var _pages: Variant = null
## What was read or renewed since the last build or `forget`, in order, for the
## tests that count a build's frame (#1993): "rows:<key>" for a whole set,
## "layout", "pages", "node:<id>" for one tree node's rows, "states".
var reads: Array[String] = []
## Tree nodes whose kept rows a build made stale (#1993).
var stale_nodes: Dictionary[String, bool] = {}
## What a build made stale and was not read again yet, in the order
## `renew_next` reads it: ["pages"], ["captions", the old ones],
## ["node", id], ["rows", key, the old set]. The old ones are held to be freed then (#2585).
var _queue: Array[Array] = []
## Tree nodes' rows read ahead of the tree's whole set (`read_ahead`), by id,
## and the nodes in tree order; empty once the set is kept.
var _ahead: Dictionary = {}
var _ahead_order: Array[String] = []
## Their captions (`HubTreeCaption.of`), read with them and kept with the
## tree's rows (#2509): a row step at the Workbench then only looks one up.
var _ahead_captions: Dictionary = {}
## Pieces `read_ahead` read since this keep was made, for the tests (#2236).
var pieces_read: int = 0
## The Workbench tree's last drawing (`HubCraftTree.drawing`), what it was
## drawn for, and the node captions worked out (#2405, PRF-2): a frame that
## asks again with the same selection and window gets the same one, and a
## stick step works out only the caption of a node not captioned yet. All of
## it goes with the tree's rows, its layout or the model (`forget`, a build).
var _drawn: Dictionary = {}
var _drawn_for: Array = []
var _captions: Dictionary = {}
## How many tree drawings were made, for the tests (#2405), and how many
## were a kept one reselected (#2509).
var drawings_made: int = 0
var reselects: int = 0
## Where the window's middle was for the kept drawing (`HubCraftTree.window_middle`).
var _drawn_middle: float = NAN
## The rows `HubTextRows.listed` last made from a kept set: [the set, the
## selection, the rows]. Kept while both hold; a renewed set is a new array.
var _listed: Array = [null, -1, null]
var _owners: HubRowOwners = null


## The rows listed last and their selectable indexes (`HubTextRows.selectable`),
## and [rows listed, selection, top] as `HubTextRows.scrolled_top` last left
## them (#2509): a step asks for both many times. A listing is a new array
## whenever what it holds could differ, so the same array means the same answer.
var _selectable_of: Array[Dictionary] = []
var _selectable: Array[int] = []
var _scrolled: Array = [null, -1, -1]


## Reads everything afresh on the next ask.
func forget() -> void:
	_listed = [null, -1, null]
	_owners = null
	_drop_drawn()
	_drop_ahead()
	_rows.clear()
	_page_rows.clear()
	_layout = {}
	_pages = null
	reads.clear()
	stale_nodes.clear()
	_queue.clear()


## Station `station`'s rows for bay slot `fit_slot`; the Parts Locker's with
## `locker` (the Workbench's other face).
func rows(model: HubModel, station: String, fit_slot: String, locker: bool) -> Array[Dictionary]:
	var wanted: String = _key(station, fit_slot, locker)
	if not _rows.has(wanted):
		reads.append("rows:" + wanted)
		var captions: Dictionary = _ahead_captions  # Read with the nodes ahead, on this model.
		if wanted == TREE_KEY:
			stale_nodes.clear()
			_drop_drawn()
		if station == HubFitBay.STATION:
			_rows[wanted] = HubFitBay.rows(model, fit_slot)
		else:
			_rows[wanted] = HubLocker.rows(model) if locker \
				else HubTextCrew.with_opening(model, station, HubStationPages.rows(model, station, _ahead))
		if wanted == TREE_KEY:
			_captions.merge(captions)
			_drop_ahead()
	return _rows[wanted]


## Page `id`'s rows (`HubStationPages.page_rows`), shown while no station is
## in use (#2584).
func page_rows(model: HubModel, id: String) -> Array[Dictionary]:
	if not _page_rows.has(id):
		reads.append("page:" + id)
		_page_rows[id] = HubStationPages.page_rows(model, id)
	return _page_rows[id]


## Reads ahead one piece of what station `station`'s opening asks for
## (#2236): one tree node's rows and caption, the tree's order, a set of rows,
## the tree's layout or the Workbench's pages. False, reading nothing, once all of it is
## kept, so that choosing the station reads nothing. The caller spreads the
## pieces over frames. Reads only; the model is not changed (MP-2).
func read_ahead(model: HubModel, station: String) -> bool:
	if not _read_piece(model, station):
		return false
	pieces_read += 1
	return true


func _read_piece(model: HubModel, station: String) -> bool:
	var tree: bool = HubCraftTree.shows(model, station)
	if tree and not _rows.has(TREE_KEY):
		if _ahead_order.is_empty():
			_ahead_order = HubCraftTree.order(model)
			if not _ahead_order.is_empty():
				return true
		for id: String in _ahead_order:
			if not _ahead.has(id):
				_ahead[id] = HubCraftRows.tree_node(model, id)
				_ahead_captions[id] = HubTreeCaption.of(model, id)
				return true
	if not _rows.has(_key(station, "", false)):
		rows(model, station, "", false)
		return true
	if tree and _layout.is_empty():
		tree_layout(model)
		return true
	if tree and _pages == null:
		bench_pages(model)
		return true
	return false


func _drop_ahead() -> void:
	_ahead.clear()
	_ahead_order.clear()
	_ahead_captions = {}


## The Workbench tree's layout as of the last `forget`.
func tree_layout(model: HubModel) -> Dictionary:
	if _layout.is_empty():
		reads.append("layout")
		_layout = HubCraftTree.layout_of(model)
		_drop_drawing()  # The captions hold: the layout is only read anew after `forget`.
	return _layout


## The Workbench tree's drawing (`HubCraftTree.drawing`) of `rows` with row
## `selected` selected and the window on `window_on`, for the hub text's
## selection `row`: the one kept while none of that changed (#2405).
## A move that keeps the window where it was only reselects the kept one
## (`HubTextReselect`, #2509).
func tree_drawing(model: HubModel, rows: Array[Dictionary], selected: int, window_on: Variant, row: int) -> Dictionary:
	var laid: Dictionary = tree_layout(model)
	var wanted: Array = [row, selected, window_on]
	if not _drawn.is_empty() and wanted == _drawn_for:
		return _drawn
	var chosen: String = HubCraftTree.selected_node(rows, selected)
	var middle: float = HubCraftTree.window_middle(model, chosen if window_on == null else str(window_on), laid)
	if middle == _drawn_middle and HubTextReselect.can(_drawn, chosen):
		_drawn = HubTextReselect.reselect(model, _drawn, rows, chosen, _captions)
		reselects += 1
	else:
		_drawn = HubCraftTree.drawing(model, rows, selected, window_on, laid, _captions)
		drawings_made += 1
	_drawn_for = wanted
	_drawn_middle = middle
	return _drawn


## The rows listed from kept set `all` with selection `row`, or null when not kept (#2405).
func listed_from(all: Array[Dictionary], row: int) -> Variant:
	return _listed[2] if is_same(_listed[0], all) and int(_listed[1]) == row else null


## Which rows of kept set `all` own which details, worked out once per set (#2509).
func owners_of(all: Array[Dictionary]) -> HubRowOwners:
	if _owners == null or not _owners.of(all):
		_owners = HubRowOwners.new(all)
	return _owners


func keep_listed(all: Array[Dictionary], row: int, listed: Array[Dictionary]) -> void:
	_listed = [all, row, listed]


func _drop_drawn() -> void:
	_drop_drawing()
	_captions.clear()
	_ahead_captions = {}


func _drop_drawing() -> void:
	_drawn = {}
	_drawn_for = []
	_drawn_middle = NAN


## Indexes into `listed` (a hub text's rows) of its selectable rows.
func selectable(listed: Array[Dictionary]) -> Array[int]:
	if not is_same(listed, _selectable_of):
		_selectable_of = listed
		_selectable = HubTextRows.selectable(listed)
	return _selectable


## Whether `top` is what scrolling `listed` with row `row` selected left last.
func scrolled_to(listed: Array[Dictionary], row: int, top: int) -> bool:
	return is_same(listed, _scrolled[0]) and int(_scrolled[1]) == row and int(_scrolled[2]) == top


func scrolled(listed: Array[Dictionary], row: int, top: int) -> void:
	_scrolled = [listed, row, top]


## The Workbench's pages (`HubBenchPages.pages`) as of the last `forget`; a
## stick flip asks for them several times.
func bench_pages(model: HubModel) -> Array[Dictionary]:
	if _pages == null:
		reads.append("pages")
		_pages = HubBenchPages.pages(model)
	return _pages


## How many sets of rows are kept now.
func kept_rows() -> int:
	return _rows.size()


## Whether a build left anything to read again.
func renewing() -> bool:
	return not _queue.is_empty()


static func _key(station: String, fit_slot: String, locker: bool) -> String:
	return station + "|" + fit_slot + ("|true" if locker else "|false")  # A step asks many times: no format string (#2509).
