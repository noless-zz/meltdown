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
## A build from the Workbench's tree face (`after_build`, #1993) is the one
## press that does not forget everything: in its frame only the built node's
## branch (the page shown) and the layout's node states are read again; the
## rest is read on later frames, one set a frame (`renew_next`), or when it is
## next asked for. A tree row a screen can show is never left stale (`fresh_near`).
##
## The walk under the arrival fade reads what a station's opening asks for
## ahead of it, a piece at a time (`read_ahead`, #2236): the Workbench's tree
## rows node by node, then its layout and pages. Read in one go at the
## Workbench's turn in the walk, they made the opening's longest frame (44 to
## 46 ms on the headset, 22 ms headless on the desktop).

const TREE_KEY: String = "craft||false"

## Each set of rows by station, bay slot and face; the values are `Array[Dictionary]`,
## kept untyped here so they are handed out as they were made, not copied.
var _rows: Dictionary = {}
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
## `renew_next` reads it: ["pages"], ["branch", branch], ["rows", key].
var _queue: Array[Array] = []
## Tree nodes' rows read ahead of the tree's whole set (`read_ahead`), by id,
## and the nodes in tree order; empty once the set is kept.
var _ahead: Dictionary = {}
var _ahead_order: Array[String] = []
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
## How many tree drawings were made, for the tests (#2405).
var drawings_made: int = 0
## The rows `HubTextRows.listed` last made from a kept set: [the set, the
## selection, the rows]. Kept while both hold; a renewed set is a new array.
var _listed: Array = [null, -1, null]


## Reads everything afresh on the next ask.
func forget() -> void:
	_listed = [null, -1, null]
	_drop_drawn()
	_drop_ahead()
	_rows.clear()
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
		if wanted == TREE_KEY:
			stale_nodes.clear()
			_drop_drawn()
		if station == HubFitBay.STATION:
			_rows[wanted] = HubFitBay.rows(model, fit_slot)
		else:
			_rows[wanted] = HubLocker.rows(model) if locker else HubStationPages.rows(model, station, _ahead)
		if wanted == TREE_KEY:
			_drop_ahead()
	return _rows[wanted]


## Reads ahead one piece of what station `station`'s opening asks for
## (#2236): one tree node's rows, the tree's order, a set of rows, the tree's
## layout or the Workbench's pages. False, reading nothing, once all of it is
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


## The Workbench tree's layout as of the last `forget`.
func tree_layout(model: HubModel) -> Dictionary:
	if _layout.is_empty():
		reads.append("layout")
		_layout = HubCraftTree.layout_of(model)
		_drop_drawn()
	return _layout


## The Workbench tree's drawing (`HubCraftTree.drawing`) of `rows` with row
## `selected` selected and the window on `window_on`, for the hub text's
## selection `row`: the one kept while none of that changed (#2405).
func tree_drawing(model: HubModel, rows: Array[Dictionary], selected: int, window_on: Variant, row: int) -> Dictionary:
	var laid: Dictionary = tree_layout(model)
	var wanted: Array = [row, selected, window_on]
	if _drawn.is_empty() or wanted != _drawn_for:
		_drawn = HubCraftTree.drawing(model, rows, selected, window_on, laid, _captions)
		_drawn_for = wanted
		drawings_made += 1
	return _drawn


## The rows listed from kept set `all` with selection `row`, or null when not kept (#2405).
func listed_from(all: Array[Dictionary], row: int) -> Variant:
	return _listed[2] if is_same(_listed[0], all) and int(_listed[1]) == row else null


func keep_listed(all: Array[Dictionary], row: int, listed: Array[Dictionary]) -> void:
	_listed = [all, row, listed]


func _drop_drawn() -> void:
	_drawn = {}
	_drawn_for = []
	_captions.clear()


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


## After upgrade `built` was built from the Workbench's tree face (#1993,
## PRF-2): renews the rows of `built`'s branch, the page shown, and the
## layout's node states; drops every other set kept and queues it for
## `renew_next`. False, having forgotten everything, when the tree's rows were
## not kept or a node's rows changed in number.
func after_build(model: HubModel, built: String) -> bool:
	if not _rows.has(TREE_KEY) or not model.tree.has_upgrade(built):
		forget()
		return false
	reads.clear()
	_queue.clear()
	_drop_drawn()  # What is held and built changed every caption.
	_drop_ahead()  # Read before the build.
	if _pages != null:
		_pages = null  # The Locker's tile lines follow what is held.
		_queue.append(["pages"])
	var dropped: Array[Array] = []
	for wanted: String in _rows.keys():
		if wanted != TREE_KEY:
			_rows.erase(wanted)
			dropped.append(["rows", wanted])
	if not _layout.is_empty():
		_layout = HubTreeRenew.with_states(model, _layout)
		reads.append("states")
	stale_nodes = HubTreeRenew.nodes(_rows[TREE_KEY])
	if not renew_nodes(model, HubTreeRenew.in_branch(model, stale_nodes.keys(), model.tree.get_upgrade(built).branch)):
		forget()
		return false
	for other: String in HubTreeRenew.branches(model, stale_nodes.keys()):
		_queue.append(["branch", other])
	_queue.append_array(dropped)
	return true


## Reads tree nodes `ids`' rows afresh in the Workbench's kept rows; false,
## dropping those rows to be read whole, when their rows changed in number.
func renew_nodes(model: HubModel, ids: Array[String]) -> bool:
	if ids.is_empty() or not _rows.has(TREE_KEY):
		return true
	_drop_drawn()
	var fresh: Variant = HubTreeRenew.spliced(model, _rows[TREE_KEY], ids)
	if fresh == null:
		_rows.erase(TREE_KEY)
		stale_nodes.clear()
		return false
	_rows[TREE_KEY] = fresh
	for id: String in ids:
		stale_nodes.erase(id)
		reads.append("node:" + id)
	return true


## The Workbench tree's rows `all` with every stale node a window of `reach` +
## 1 rows around selectable row `row` can show renewed (#1993), so nothing
## shown is stale; `all` itself when none was.
func fresh_near(model: HubModel, all: Array[Dictionary], row: int, reach: int) -> Array[Dictionary]:
	if stale_nodes.is_empty():
		return all
	var stale: Array[String] = []
	for id: String in HubTreeRenew.near(all, row, reach):
		if stale_nodes.has(id):
			stale.append(id)
	if stale.is_empty():
		return all
	renew_nodes(model, stale)
	return rows(model, HubCraftTree.STATION, "", false)


## One frame's share of what the last build made stale (#1993): reads the next
## queued set not read again yet. What it read ("rows:<key>", "pages",
## "branch:<branch>"), or "" with nothing left.
func renew_next(model: HubModel) -> String:
	while not _queue.is_empty():
		var next: Array = _queue.pop_front()
		match str(next[0]):
			"pages":
				if _pages == null:
					bench_pages(model)
					return "pages"
			"branch":
				var ids: Array[String] = HubTreeRenew.in_branch(model, stale_nodes.keys(), str(next[1]))
				if not ids.is_empty():
					renew_nodes(model, ids)
					return "branch:" + str(next[1])
			"rows":
				var wanted: String = str(next[1])
				if not _rows.has(wanted):
					var parts: PackedStringArray = wanted.split("|")
					rows(model, parts[0], parts[1], parts[2] == "true")
					return "rows:" + wanted
	return ""


## Whether a build left anything to read again.
func renewing() -> bool:
	return not _queue.is_empty()


static func _key(station: String, fit_slot: String, locker: bool) -> String:
	return "%s|%s|%s" % [station, fit_slot, locker]
