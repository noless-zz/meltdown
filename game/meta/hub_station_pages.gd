class_name HubStationPages
extends RefCounted

## Which rows of the hub's pages each station of the home base room shows
## (#1299, decision record 0012). The ids are the room's stations
## (`HubRoomSpec.STATION_IDS`; `meta/` cannot read `view/`, so a test keeps the
## two lists equal). The Fitting Bay page holds the ways into the mine as well
## as the slots; its resume and launch rows carry a group and have stations of
## their own. The Parts Locker sits on the Workbench, under what can be built
## from it, or, when the hub file draws it (#1413), on the Workbench's second
## face (`HubLocker`), switched to by a row at the top of the first.
## The Logbook's console shows its title only: its wall billboard (#1773) is
## the Logbook, and the console keeps its place in the room (#1827).

## Row groups of the Fitting Bay page.
const GROUP_LAUNCH: String = "launch"
const GROUP_RESUME: String = "resume"
## Station id to the pages whose rows it shows, in order, and the row group it
## keeps ("" for rows of no group), and `also` a second group it keeps. The
## first page's title is the station's; a `title_only` station shows that
## title and no rows, so A there selects and changes nothing (#1827).
const STATIONS: Dictionary[String, Dictionary] = {
	"crew": {"pages": [HubConfig.CREW], "group": ""},
	"logbook": {"pages": [HubConfig.STATS], "group": "", "title_only": true},  # The billboard is the Logbook (#1827).
	"craft": {"pages": [HubConfig.CRAFT, HubConfig.STORE], "group": ""},
	"fit": {"pages": [HubConfig.FIT], "group": ""},
	"resume": {"pages": [HubConfig.FIT], "group": GROUP_RESUME},
	# Resume first, so it is the highlighted action while a run waits (#1547).
	"launch": {"pages": [HubConfig.FIT], "group": GROUP_LAUNCH, "also": GROUP_RESUME},
	# Its rows and title come from outside the meta layer (`HubOutside`, #2297).
	"coop": {"pages": [], "group": "", "outside": true},
}


## Station `station`'s rows: its pages' rows of its group, a later page
## starting under its title. A station with no row of its group shows the
## group's empty line. The Workbench draws its tree in place of the Workbench
## page's rows when the hub file has one (#1367); the Parts Locker stays under it.
## `ahead` holds tree nodes' rows read already (`HubCraftTree.rows`, #2236).
static func rows(model: HubModel, station: String, ahead: Dictionary = {}) -> Array[Dictionary]:
	var spec: Dictionary = STATIONS[station]
	var out: Array[Dictionary] = []
	if spec.get("title_only", false) or spec.get("outside", false):
		return out
	var pages: Array = spec["pages"]
	if HubLocker.shows(model, station):
		out.append(HubLocker.switch_row(model, HubLocker.TREE))
		pages = pages.filter(func(page: Variant) -> bool: return str(page) != HubConfig.STORE)
	for i: int in pages.size():
		var kept: Array[Dictionary] = []
		var page: String = str(pages[i])
		var page_rows_of: Array[Dictionary] = HubCraftTree.rows(model, ahead) \
			if page == HubConfig.CRAFT and HubCraftTree.shows(model, station) else page_rows(model, page)
		for entry: Dictionary in page_rows_of:
			var group: String = str(entry.get("group", ""))
			if group == str(spec["group"]) or group == str(spec.get("also", "-")):
				kept.append(entry)
		if i > 0 and not kept.is_empty():
			out.append(HubRows.shown(model.page_title(page)))
		out.append_array(kept)
	if out.is_empty() and spec["group"] == GROUP_RESUME:
		out.append(HubRows.shown(model.config.words.row("resume_none")))
	return HubBoard.trim(model, station, out)


## Page `id`'s rows, as the flat panel shows them.
static func page_rows(model: HubModel, id: String) -> Array[Dictionary]:
	match id:
		HubConfig.CREW:
			return HubRows.crew(model) + HubSummaryRows.rows(model)
		HubConfig.STATS:
			return HubRows.stats(model)
		HubConfig.STORE:
			return HubRows.store(model)
		HubConfig.CRAFT:
			return HubCraftRows.rows(model)  # Costs, numbers and unlocks (#1317).
	return HubFitRows.rows(model)


## Rows a screen shows at once (`max_rows_visible` in the hub file): fewer
## while picking a slot on the bay's drawn ship (`fit_slot` ""), so the ship has
## the face, and where a drawing takes the rest of it: a mount's bars (#1385),
## the Workbench's `tree` (#1367) or `locker` (#1413), a board (#1368).
static func rows_shown(model: HubModel, station: String, fit_slot: String, tree: bool, locker: bool) -> int:
	if station == HubFitBay.STATION and fit_slot == "" and model.config.fit_layout.has_ship():
		return model.config.fit_layout.slot_rows_visible
	if station == HubFitBay.STATION and HubFitBoard.rows_shown(model, fit_slot) > 0:
		return HubFitBoard.rows_shown(model, fit_slot)
	if locker:
		return model.config.locker.rows_visible
	if tree:
		return model.config.craft_tree.rows_visible
	if HubBoard.shows(model, station):
		return model.config.boards.rows_visible
	return model.config.max_rows_visible
