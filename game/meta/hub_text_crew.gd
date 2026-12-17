class_name HubTextCrew
extends RefCounted

## The Crew station's opening line (#2530, part of #2519, CRW-1, CRW-2,
## DEV-7): the owner, finding it, "I don't know what information is there".
## Before its list of roles the station says in one line what it holds: how
## many miners were rescued, in how many roles, and that they give boosts
## ("Rescued 37, 4 roles, boosts"). The words are the hub file's
## `crew_opening` rows (ARC-4). The line cannot be selected, so the stick
## still starts on the first role. Reads the model and changes nothing (MP-2).


## The opening row: a shown, unselectable line.
static func opening(model: HubModel) -> Dictionary:
	var words: HubWords = model.config.words
	var groups: Array[Dictionary] = model.crew_groups()
	if groups.is_empty():
		return HubRows.shown(words.row("crew_opening_none"))
	var count: int = 0
	for group: Dictionary in groups:
		count += int(group["count"])
	var key: String = "crew_opening_one_role" if groups.size() == 1 else "crew_opening"
	return HubRows.shown(words.row(key, {"count": count, "roles": groups.size()}))


## `rows`, station `station`'s, with the opening line first on the Crew station.
static func with_opening(model: HubModel, station: String, rows: Array[Dictionary]) -> Array[Dictionary]:
	if station != HubBoard.CREW_STATION:
		return rows
	var out: Array[Dictionary] = [opening(model)]
	out.append_array(rows)
	return out
