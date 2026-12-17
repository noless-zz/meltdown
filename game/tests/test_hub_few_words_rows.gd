extends "res://tests/hub_few_words_checks.gd"

## Every shipped hub text fits `max_row_chars` (#1300, CRW-2, CMF-8, decision
## record 0012), filled with the longest names and numbers the data can give.
## Separate from `test_hub_few_words.gd`, which keeps the screen limit, note,
## scrolling and action cases, so each file stays under the 300-line limit
## (issue #2123).

## Numbers that fill a row in the length test: wider than any a run reaches.
const WIDE_COUNT: int = 999
const WIDE_LEVEL: int = 99
const WIDE_TIER: int = 9
const WIDE_SEED: int = 2147483647
## Wider than any number a part file gives an upgrade's effect.
const WIDE_EFFECT: String = "-100%"
## Rows whose length is not the hub file's to bound: none since the Workbench
## shows one fact per line (#1367, #1353).
const LIST_ROWS: Array[String] = []


static func _longest(names: Array[String]) -> String:
	var best: String = ""
	for name: String in names:
		best = name if name.length() > best.length() else best
	return best


## Every text the hub file holds, filled with the longest names the shipped
## data can put in it, fits `max_row_chars`. A slot row is filled per slot
## kind with the longest thing that kind can hold, since only that can show.
## The Workbench's rows hold one fact each (#1367): one component's cost, one
## number, one unlock, one reason, each filled with the longest the data gives.
func test_every_shipped_text_fits_a_row() -> String:
	var hub: HubText = _hub(Profile.new())
	var config: HubConfig = hub.model.config
	var words: HubWords = config.words
	var upgrades: Array[String] = []
	for upgrade: UpgradeDef in hub.model.tree.upgrades:
		upgrades.append(upgrade.display_name)
	var components: Array[String] = []
	for kind: ComponentDef in hub.model.components.kinds:
		components.append(kind.display_name)
	var roles: CrewRoles = _roles()
	var role_names: Array[String] = []
	var amounts: Array[int] = []
	for id: String in roles.ids:
		role_names.append(roles.role_name(id))
		amounts.append(roles.cap(roles.benefit_stat(id)))
	var slot_names: Array[String] = []
	for kind: String in HubWords.SLOT_KINDS:
		slot_names.append(words.slot_name(kind, 8))
	var stats: Array[String] = []
	stats.assign(words.stat_names.values())
	var filled: Dictionary[String, String] = {
		"name": _longest(upgrades), "role": _longest(role_names), "stat": _longest(stats),
		"amount": str(amounts.max()), "count": str(WIDE_COUNT), "tier": str(WIDE_TIER),
		"level": str(WIDE_LEVEL), "seed": str(WIDE_SEED), "part": _longest(_part_names(hub)),
		"have": str(WIDE_COUNT), "need": str(WIDE_COUNT),
		# A locker note names one upgrade, a move note one slot (#1336).
		"names": _longest(upgrades), "from": _longest(slot_names),
		# Ship summary numbers (#1357): wider than any ship file value or crew total.
		"current": str(WIDE_COUNT), "stock": str(WIDE_COUNT), "before": str(WIDE_COUNT), "after": str(WIDE_COUNT),
		"change": "+%d" % amounts.max(),
		# The Crew station's opening line (#2530): no more roles held than the roles file names.
		"roles": str(roles.ids.size()),
	}
	# One fact per Workbench line (#1367): one component's cost, one number, one reason.
	filled["cost"] = words.row("cost_item", {"name": _longest(components), "have": WIDE_COUNT, "need": WIDE_COUNT})
	var effects: Array[String] = []
	for key: String in words.effect_names:
		effects.append(words.effect(key, WIDE_EFFECT))
	filled["effect"] = _longest(effects)
	filled["reason"] = _longest([words.row("locked_needs", filled), words.row("locked_short", {"count": WIDE_COUNT,
		"name": _longest(components)})])
	var texts: Dictionary[String, String] = {"empty_crew": config.empty_crew, "empty_store": config.empty_store}
	for id: String in config.pages:
		texts["title " + id] = config.title(id)
	for key: String in HubWords.PLACEHOLDERS:
		if not LIST_ROWS.has(key) and key != "slot_row":
			texts[key] = words.row(key, filled)
	texts["store_row"] = words.row("store_row", {"name": _longest(components), "count": WIDE_COUNT})
	for slot: Dictionary in hub.model.fit_slots():
		texts["slot_row " + slot["slot"]] = _longest_slot_row(hub, slot, filled)
	for key: String in texts:
		if texts[key].length() > config.max_row_chars:
			return "%s \"%s\" has %d characters, more than %d" % [key, texts[key], texts[key].length(), config.max_row_chars]
	return ""


## The ship file's part ids, the way a slot row shows them.
static func _part_names(hub: HubText) -> Array[String]:
	var names: Array[String] = []
	var loadout: Dictionary = hub.model.ship_data.get(ShipTuning.LOADOUT_KEY, {})
	for kind: Variant in loadout:
		for part: Variant in loadout[kind]:
			names.append(str(part))
	return names


static func _longest_slot_row(hub: HubText, slot: Dictionary, filled: Dictionary) -> String:
	var words: HubWords = hub.model.config.words
	var fitted: Array[String] = [words.row("slot_empty"), words.row("slot_stock"),
		words.row("slot_part", {"part": filled["part"]})]
	for upgrade: UpgradeDef in hub.model.tree.upgrades:
		if upgrade.kind == HubText.FITS.get(slot["kind"], ""):
			fitted.append(words.row("slot_upgrade", {"name": upgrade.display_name}))
	var slot_name: String = words.slot_name(slot["kind"], slot["index"])
	return words.row("slot_row", {"slot": slot_name, "fitted": _longest(fitted)})
