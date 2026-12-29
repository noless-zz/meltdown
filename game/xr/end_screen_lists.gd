class_name EndScreenLists
extends RefCounted

## What the end screens list (#1376, CRF-2, RUN-7, SLV-3, PLT-2; the owner's G4
## note #1356): an escape lists what this level banked, by kind, and the miners
## brought out; a lost ship lists what earlier escapes kept and what this level
## lost. Both name the base in their prompt when the press ends the run.
##
## It words plain copies of counts handed to it and never reads the session,
## so nothing here can write simulation state (MP-2). The component lists are
## worded by `StatusPanelTally.items_text`, the same "2 Cell Salts, 1 Core
## Glass" the cockpit's tally shows; the words come from `EndScreenListsLook`
## (ARC-4).
##
## The screens draw the same counts as rows of icons with counts under a
## heading (#1810): `escape_rows` and `destroyed_rows` give each row as
## {"heading": text, "entries": [{"group", "id", "count"}, ..]}, the ids looked
## up in the home base's icon set (`HubIcons`) so a component shows the same
## picture there and here. The escape's miners entry also has a "rank" when
## they get one (#2729), drawn as the bars they will wear in the tavern.

## Where an id's icon is looked for, in order: components first, then the
## ship's parts, so a lost part would show its own picture.
const ITEM_GROUPS: Array[String] = ["component", "part_family", "weapon", "utility"]
## The Logbook's rescued-miners picture stands for the miners on both screens.
const MINERS_GROUP: String = "logbook"
const MINERS_ID: String = "miners_rescued"
## The key of the miners' rank in their entry; left out when none shows.
const RANK: String = "rank"

## What an end screen says of the haul kept before its level: that of the run's earlier
## escapes, only that since the launch, or nothing (#3237).
enum Kept { EARLIER, SINCE_LAUNCH, LEFT_OUT }

var look: Dictionary
var icons: HubIcons
## The tavern's crowd file, read only for how a rank looks.
var crowd: HubTavernCrowdSpec
var _tally: StatusPanelTally


## `p_look` is the lists' look; `names` maps a component id to the name shown;
## `p_icons` is the icon set and `p_crowd` the tavern's look, the shipped ones when null.
func _init(p_look: Dictionary = EndScreenListsLook.FALLBACK, names: Dictionary[String, String] = {},
		p_icons: HubIcons = null, p_crowd: HubTavernCrowdSpec = null) -> void:
	look = p_look
	icons = p_icons if p_icons != null else HubIcons.load_file()
	crowd = p_crowd if p_crowd != null else HubTavernCrowdSpec.load_shipped()
	# The tally words the items only through `tally_none_text`.
	_tally = StatusPanelTally.new({"tally_none_text": look["none_text"]}, names)


## The shipped look and component names.
static func load_shipped() -> EndScreenLists:
	return EndScreenLists.new(EndScreenListsLook.load_file(), StatusPanelTally.shipped_names())


## The escape screen's lines: this level's `collected` components, banked on
## the press, and its `rescued` miners.
func escape_text(collected: Dictionary, rescued: int) -> String:
	return "\n".join([
		(look["banked_text"] as String).replace(EndScreenListsLook.ITEMS_TAG, items(collected)),
		(look["brought_out_text"] as String).replace(EndScreenListsLook.MINERS_TAG, str(maxi(rescued, 0))),
	])


## The destroyed screen's lines: the run's `kept` banked components, and this
## level's `lost` components and `lost_miners`. `which` says how `kept` is told.
func destroyed_text(kept: Dictionary, lost: Dictionary, lost_miners: int, which: Kept = Kept.EARLIER) -> String:
	return _after_kept(kept, which, (look["lost_text"] as String).replace(EndScreenListsLook.ITEMS_TAG, items(lost))
		.replace(EndScreenListsLook.MINERS_TAG, str(maxi(lost_miners, 0))))


## The escape screen's rows: the `collected` components banked, and the
## `rescued` miners brought out, with the `rank` they get (0 when not known).
## The rank is left out with no miners, or when the tavern's look was refused.
func escape_rows(collected: Dictionary, rescued: int, rank: int = 0) -> Array[Dictionary]:
	var miners: Dictionary = _row(look["brought_out_heading"], {}, maxi(rescued, 0))
	var shown: int = crowd.ranks.shown(rank) if crowd.error == "" else 0
	if rescued > 0 and shown > 0:
		miners["entries"][0][RANK] = shown
	return [_row(look["banked_heading"], collected, -1), miners]


## A co-op escape's rows (#3017): the team's banked `collected`, then one row
## per pilot in ship order, headed "You" for `own_ship` and "Pilot N" for the
## others, with the components that ship took (`taken`, `ShipState.taken`) and
## the miners it brought out (`miners`, by ship), with the `rank` they get.
func pilot_rows(collected: Dictionary, taken: Array[Dictionary], miners: Array[int], own_ship: int,
		rank: int = 0) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [_row(look["banked_heading"], collected, -1)]
	var shown: int = crowd.ranks.shown(rank) if crowd.error == "" else 0
	for ship: int in miners.size():
		var row: Dictionary = _row(pilot_heading(ship, own_ship), taken[ship] if ship < taken.size() else {},
			maxi(miners[ship], 0))
		if miners[ship] > 0 and shown > 0:
			(row["entries"] as Array)[-1][RANK] = shown
		rows.append(row)
	return rows


## `pilot_rows` worded for checks and logs: one line per pilot.
func pilot_text(collected: Dictionary, taken: Array[Dictionary], miners: Array[int], own_ship: int) -> String:
	var lines: Array[String] = [(look["banked_text"] as String).replace(EndScreenListsLook.ITEMS_TAG, items(collected))]
	for ship: int in miners.size():
		lines.append("%s: %s | %s" % [pilot_heading(ship, own_ship), items(taken[ship] if ship < taken.size() else {}),
			(look["brought_out_text"] as String).replace(EndScreenListsLook.MINERS_TAG, str(maxi(miners[ship], 0)))])
	return "\n".join(lines)


## The heading of ship `ship`'s row: "You" for `own_ship`, else its slot number.
func pilot_heading(ship: int, own_ship: int) -> String:
	if ship == own_ship:
		return look["own_pilot_heading"]
	return (look["pilot_heading"] as String).replace(EndScreenListsLook.NUMBER_TAG, str(ship + 1))


## The destroyed screen's rows: the run's `kept` components, and this level's
## `lost` components with its `lost_miners`.
func destroyed_rows(kept: Dictionary, lost: Dictionary, lost_miners: int,
		which: Kept = Kept.EARLIER) -> Array[Dictionary]:
	return _below_kept(kept, which, _row(look["lost_heading"], lost, maxi(lost_miners, 0)))


## `destroyed_text` for a pilot whose co-op team flies on (#3078): what the team
## `found` on this level is not lost yet. No miners: those a lost ship carried
## are gone, and a teammate's are not known until they are out.
func waiting_text(kept: Dictionary, found: Dictionary, which: Kept = Kept.EARLIER) -> String:
	return _after_kept(kept, which, (look["waiting_text"] as String).replace(EndScreenListsLook.ITEMS_TAG, items(found)))


## `waiting_text` as the screen's rows.
func waiting_rows(kept: Dictionary, found: Dictionary, which: Kept = Kept.EARLIER) -> Array[Dictionary]:
	return _below_kept(kept, which, _row(look["waiting_heading"], found, -1))


## The line for the components `kept` from the run's earlier escapes; a co-op
## escape screen lists it too (#2999). Who leaves it out does not ask for it.
func kept_text(kept: Dictionary, which: Kept = Kept.EARLIER) -> String:
	var words: String = look["since_launch_text"] if which == Kept.SINCE_LAUNCH else look["kept_text"]
	return words.replace(EndScreenListsLook.ITEMS_TAG, items(kept))


## `kept_text` as an icon row.
func kept_row(kept: Dictionary, which: Kept = Kept.EARLIER) -> Dictionary:
	return _row(look["since_launch_heading"] if which == Kept.SINCE_LAUNCH else look["kept_heading"], kept, -1)


## The icon group `id` is drawn from: the first of `ITEM_GROUPS` that has it,
## else "component", whose lookup then draws the plain marker and warns.
func group_of(id: String) -> String:
	for group: String in ITEM_GROUPS:
		if icons.has_icon(group, id):
			return group
	return ITEM_GROUPS[0]


## The prompt when the press ends the run and opens the base; `xr_running`
## picks the build, and `hand` the pointing hand whose confirm button the
## headset prompt names (#1573).
func base_prompt(xr_running: bool, hand: String = AimHand.RIGHT) -> String:
	return ConfirmPrompt.fill(look["base_prompt_xr"], hand) if xr_running else look["base_prompt_flat"]


## The escape screen's prompt when the press opens the choice of the next shaft
## (#3114), for the build and hand as in `base_prompt`.
func shaft_prompt(xr_running: bool, hand: String = AimHand.RIGHT) -> String:
	return ConfirmPrompt.fill(look["shaft_prompt_xr"], hand) if xr_running else look["shaft_prompt_flat"]


## `counts` worded by kind, or the look's `none_text`.
func items(counts: Dictionary) -> String:
	return _tally.items_text(StatusPanelTally.counts_of(counts))


## The icon rows for a screen at `at` from the eye point, sized from the
## screen title's `title_cap_m` and drawn at `pixel_size` like its words.
func make_rows(at: Vector3, title_cap_m: float, pixel_size: float) -> EndScreenIconRows:
	return EndScreenIconRows.new(self, at, title_cap_m, pixel_size)


## `line` below the line for `kept`, or alone when that is left out.
func _after_kept(kept: Dictionary, which: Kept, line: String) -> String:
	return line if which == Kept.LEFT_OUT else "\n".join([kept_text(kept, which), line])


## `_after_kept` for rows.
func _below_kept(kept: Dictionary, which: Kept, row: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [row]
	if which != Kept.LEFT_OUT:
		rows.push_front(kept_row(kept, which))
	return rows


## One row: `counts` by kind in id order, then `miners` when 0 or more.
func _row(heading: String, counts: Dictionary, miners: int) -> Dictionary:
	var entries: Array[Dictionary] = []
	var typed: Dictionary[String, int] = StatusPanelTally.counts_of(counts)
	for id: String in StatusPanelTally.sorted_ids(typed):
		entries.append({"group": group_of(id), "id": id, "count": typed[id]})
	if miners >= 0:
		entries.append({"group": MINERS_GROUP, "id": MINERS_ID, "count": miners})
	return {"heading": heading, "entries": entries}
