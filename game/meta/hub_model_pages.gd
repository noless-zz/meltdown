class_name HubModelPages
extends RefCounted

## What the hub's five pages list (CRW-2, CRF-3, CRF-4, #1033), split from
## `HubModel` (#2118) to keep that file under the size limit: the parts the hub
## was given and the read-only page listings. `HubModel` extends this, so every
## name here is still reached through it; the actions that change the profile
## or fitting stay there. Nothing here writes simulation state (MP-2).

var config: HubConfig
var profile: Profile
var tree: UpgradeTree
var fitting: Fitting
var roles: CrewRoles
var components: ComponentList
## The parsed ship file; read only.
var ship_data: Dictionary = {}


## Page ids in the file's order.
func pages() -> Array[String]:
	return config.pages.duplicate()


func page_title(id: String) -> String:
	return config.title(id)


## Each crew member in the order they joined: `id`, `role`, `role_name`, and the
## benefit's `stat` and `amount`. A role the roles file does not know keeps its
## id with an empty name, stat "" and amount 0, so the hub can still list it.
func crew() -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	for member: Dictionary in profile.crew:
		var role: String = member[Profile.CREW_ROLE]
		members.append({
			"id": member[Profile.CREW_ID],
			"role": role,
			"role_name": roles.role_name(role),
			"stat": roles.benefit_stat(role),
			"amount": roles.benefit_amount(role),
		})
	return members


## The crew counted by role, with the total each role gives (`CrewGroups.of`, #1336).
func crew_groups() -> Array[Dictionary]:
	return CrewGroups.of(profile, roles)


## The profile's seven lifetime counters (#1095), keyed as `ProfileStats.KEYS`
## and in that order. A profile read from a file older than version 3 has no
## stats on disk; `Profile` gives it zeros, and so does a missing stats object.
func stats() -> Dictionary:
	if profile.stats == null:
		return ProfileStats.new().to_dict()
	return profile.stats.to_dict()


## Banked components, tier first then id: `id`, `name`, `tier`, `count`. A kind
## no component file describes shows its id as the name and tier 0.
func store() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: String in profile.banked:
		var kind: ComponentDef = components.get_kind(id)
		rows.append({
			"id": id,
			"name": kind.display_name if kind != null else id,
			"tier": kind.tier if kind != null else 0,
			"count": profile.banked[id],
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["tier"] != b["tier"]:
			return a["tier"] < b["tier"]
		return a["id"] < b["id"])
	return rows


## Upgrades that can be crafted now, as `Crafting.available` orders them.
func craftable() -> Array[String]:
	return Crafting.available(profile, tree)


## Upgrades neither crafted nor craftable, each `{"id", "reason"}` with the
## reason from `UpgradeTree.missing`, in the same order as `craftable`.
func locked() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for upgrade: UpgradeDef in ordered_upgrades():
		if profile.crafted.has(upgrade.id):
			continue
		var reason: String = tree.missing(upgrade.id, profile.crafted, profile.banked)
		if reason != "":
			rows.append({"id": upgrade.id, "reason": reason})
	return rows


## Upgrades already crafted, in the same order as `craftable`.
func crafted() -> Array[String]:
	var ids: Array[String] = []
	for upgrade: UpgradeDef in ordered_upgrades():
		if profile.crafted.has(upgrade.id):
			ids.append(upgrade.id)
	return ids


## Every weapon slot, then each utility slot the ship has, then the shield,
## hull and engine part slots (#1094): `slot` (as `fit` takes it), `kind`,
## `index`, the fitted `upgrade` ("" for none, which for a part slot means the
## ship's stock numbers) and the ship file's `part` in that slot ("" for none;
## always "" for a part slot, whose stock is numbers, not a part id).
func fit_slots() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var base: Dictionary = {}
	if typeof(ship_data.get(ShipTuning.LOADOUT_KEY)) == TYPE_DICTIONARY:
		base = ship_data[ShipTuning.LOADOUT_KEY]
	var counts: Dictionary[String, int] = {
		Fitting.PRIMARY: ShipLoadout.SLOTS_PER_KIND,
		Fitting.SECONDARY: ShipLoadout.SLOTS_PER_KIND,
		Fitting.UTILITY: int(ship_data.get(ShipTuning.UTILITY_SLOTS_KEY, 0)),
	}
	for kind: String in Fitting.KEYS:
		var parts: Array = base.get(kind, []) if typeof(base.get(kind)) == TYPE_ARRAY else []
		var ids: Array[String] = fitting.ids_of(kind)
		for index: int in counts[kind]:
			rows.append({
				"slot": "%s[%d]" % [kind, index],
				"kind": kind,
				"index": index,
				"upgrade": ids[index] if index < ids.size() else "",
				"part": str(parts[index]) if index < parts.size() else "",
			})
	for kind: String in Fitting.PART_KEYS:
		rows.append({"slot": kind, "kind": kind, "index": 0, "upgrade": fitting.parts[kind], "part": ""})
	return rows


## The tree's upgrades ordered as `Crafting.available` orders them.
func ordered_upgrades() -> Array[UpgradeDef]:
	var ordered: Array[UpgradeDef] = tree.upgrades.duplicate()
	ordered.sort_custom(Crafting._before)
	return ordered
