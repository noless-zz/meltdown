class_name HubCrewFigures
extends RefCounted

## The Crew Quarters as pictures (#1557, part of playtest #1539, CRW-1,
## CRW-2, ARC-4; the owner: "icon and graphics should be bigger design than
## text"). Each crew role is a figure: a large role icon, how many hold it
## ("×2") and what they give as an attribute icon and a number ("+10"). A role
## the roles file names that nobody holds yet is an empty place, drawn as an
## outline. Only the selected role is said in words, on the station
## template's card: its name and its benefit.
##
## Data only: `xr/` lays the figures on the template's picture side and draws
## them. Reads the model and changes nothing (MP-2).

const FIGURE: String = "figure"
## An empty place's id; a held role's is `HubBoard.CREW_PREFIX` and its role.
const EMPTY_PREFIX: String = "empty:"


## One figure per role held, in the order the rows list them, then one empty
## place per role in the roles file nobody holds. Each is {"type": "figure",
## "id", "selected", "empty", "icon", "count", "figure_icon", "figure",
## "column", "columns", "at"}; an empty place has no count, figure icon or
## figure. Placed in `tile_columns` columns from `top_y_m` as the Logbook's
## tiles are, which `xr/` replaces with the template's picture side.
static func figures(model: HubModel, chosen: String) -> Array[Dictionary]:
	var layout: HubBoardLayout = model.config.boards
	var words: HubWords = model.config.words
	var out: Array[Dictionary] = []
	var held: Dictionary[String, bool] = {}
	for group: Dictionary in model.crew_groups():
		var role: String = group["role"]
		held[role] = true
		var stat: String = ShipSummary.CREW_SHIP_KEYS.get(group["stat"], group["stat"])
		var id: String = HubBoard.CREW_PREFIX + role
		out.append({"type": FIGURE, "id": id, "selected": id == chosen, "empty": false,
			"icon": {"group": "crew", "id": role}, "count": words.row("crew_count", {"count": group["count"]}),
			"figure_icon": HubBoard.attribute(model, stat), "figure": HubSummaryRows.signed(float(group["total"]))})
	if model.roles != null and model.roles.error == "":
		for role: String in model.roles.ids:
			if not held.has(role):
				out.append({"type": FIGURE, "id": EMPTY_PREFIX + role, "selected": false, "empty": true,
					"icon": {"group": "crew", "id": role}, "count": "", "figure_icon": {}, "figure": ""})
	for i: int in out.size():
		var line: int = i / layout.tile_columns
		out[i]["column"] = i % layout.tile_columns
		out[i]["columns"] = layout.tile_columns
		out[i]["at"] = Vector2(0.0, layout.top_y_m - layout.tile_height_m * (float(line) + 0.5))
	return out


## The template card for the selected role (`chosen`, a figure's id): its row
## words ("Shield Technician ×2") and its benefit ("+10 Shield"), as the flat
## panel's row and note say them, and `ranks` (#2715): for each rank held,
## lowest first, {"rank", "count", "text" ("×3")}; a rank nobody holds has none.
## `xr/` draws each as the tavern's rank mark beside its count. With no crew,
## the empty row and its note and no ranks.
## {} when `chosen` is no role held and there is crew.
static func card(model: HubModel, chosen: String) -> Dictionary:
	var words: HubWords = model.config.words
	var groups: Array[Dictionary] = model.crew_groups()
	var name: String = ""
	var benefit: String = ""
	var ranks: Array[Dictionary] = []
	for group: Dictionary in groups:
		if HubBoard.CREW_PREFIX + str(group["role"]) != chosen:
			continue
		var role: String = group["role_name"] if group["role_name"] != "" else group["role"]
		name = words.row("crew_capped_row" if group["capped"] else "crew_row", {"role": role, "count": group["count"]})
		benefit = words.row("crew_note", {"amount": group["total"], "stat": words.stat_name(group["stat"])})
		ranks = rank_counts(model, group)
	if groups.is_empty():
		name = model.config.empty_crew
		benefit = words.row("empty_crew_note")
	if name == "":
		return {}
	return {"id": chosen, "name": name, "numbers": [benefit], "costs": [], "needs_text": "", "have_text": "",
		"state": "", "status": "", "can_craft": false, "ranks": ranks}


## The ranks `group` (`CrewGroups.of`'s) holds, lowest first, each
## {"rank", "count", "text"}; read from the group, so the crew is not counted
## again for a card (#2649).
static func rank_counts(model: HubModel, group: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var held: Array = group.get("ranks", [])
	for i: int in held.size():
		if int(held[i]) > 0:
			out.append({"rank": i + 1, "count": int(held[i]),
				"text": model.config.words.row("crew_count", {"count": int(held[i])})})
	return out
