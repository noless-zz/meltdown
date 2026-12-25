class_name HubModel
extends HubModelPages

## What the hub lists and what its actions do (CRW-2, CRF-3, CRF-4, CRW-1, #1033),
## with no scene: five pages (crew, stats, store, craft, fit) in the order of
## `data/hub/hub.json`, and the craft, fit and launch actions. The fields and
## the page listings are in the base `HubModelPages` (#2118).
##
## The actions change only the profile and fitting this model was given; they
## never write simulation state (MP-2). Saving them is the caller's job, through
## `ProfileStore` and `FittingStore`. Every refusal is the reason `Crafting` or
## `Fitting` gave, unchanged, so the hub and the tests read the same words.
##
## A suspended run (RUN-8, #949) is handed in as its `RunSave` through
## `set_waiting`; the model opens no save file itself (#1106). Starting a new run
## while one waits is allowed: the caller discards the waiting save.

## `resume`'s reason when no suspended run waits.
const NO_RUN_WAITING: String = "no suspended run is waiting"

## The suspended run waiting to resume, or null; read only.
var waiting_run: RunSave = null
## Launch was chosen while a run waits, and the hub now asks before starting a
## new run (#1547); cleared by `set_waiting` and by the hub text leaving the
## station. Never saved.
var launch_asking: bool = false
## The part files' numbers the Workbench shows (#1317); empty until the caller
## sets the shipped ones, and then upgrades show no numbers.
var parts: HubPartInfo = HubPartInfo.new()
## The shafts a run offers between levels, read only; the hangar door names
## them under the first mine (#1775). Null when the caller has none.
var shafts: ShaftOffer = null
## The hangar door's first-mine pick (#1920); never saved, changes no run.
var first_mine: HubFirstMine = HubFirstMine.new()
## How often the whole crew was counted, for the tests (#2649).
var crew_counts: int = 0

var _crew_count: CrewCount = null


static func create(p_config: HubConfig, p_profile: Profile, p_roles: CrewRoles, p_components: ComponentList,
		p_tree: UpgradeTree, p_fitting: Fitting, p_ship_data: Dictionary) -> HubModel:
	var model: HubModel = HubModel.new()
	model.config = p_config
	model.profile = p_profile
	model.roles = p_roles
	model.components = p_components
	model.tree = p_tree
	model.fitting = p_fitting
	# A copy, so nothing the hub does can reach the caller's ship data.
	model.ship_data = p_ship_data.duplicate(true)
	return model


## Crafts upgrade `id`. Returns `Crafting.craft`'s reason unchanged, "" on success.
func craft(id: String) -> String:
	return Crafting.craft(profile, tree, id)


## Puts upgrade `id` in `slot` ("primary[0]", "utility[1]", ..., or a part
## slot "shield", "hull", "engine"), or empties it when `id` is "" (a part slot
## then goes back to stock). Returns `Fitting.check`'s reason unchanged and
## leaves the fitting as it was on a refusal; "" on success, keeping every other
## slot, parts included. A slot name that is not one of the fitting's slots is
## refused before the check.
func fit(slot: String, id: String) -> String:
	var candidate: Fitting = FittingSlots.copy(fitting)
	if not FittingSlots.put(candidate, slot, id):
		return "unknown slot \"%s\"" % slot
	return _take(candidate)


## Moves upgrade `id` from the slot it is fitted in to `slot` in one step
## (#1336): one crafted upgrade, a gun aside, is one item, so a second slot gets
## it by a move, never as a copy. Returns `Fitting.move`'s or `Fitting.check`'s reason
## unchanged, leaving the fitting as it was; "" on success.
func move(slot: String, id: String) -> String:
	var candidate: Fitting = FittingSlots.copy(fitting)
	var reason: String = candidate.move(id, slot)
	if reason != "":
		return reason
	return _take(candidate)


## Unmounts every fitted upgrade in one step (#1357): the next launch flies
## the ship file as it is. Crafted upgrades stay crafted and the crew stays.
## Always "" (an empty fitting always passes `Fitting.check`).
func strip() -> String:
	return _take(Fitting.new())


## The ship as the next launch flies it (`ShipSummary.of`, #1357).
func summary() -> Array[Dictionary]:
	return _summary_of(fitting)


## What pressing a fit or move `action` (as `HubText.selected` gives it) would
## change, as `ShipSummary.changes`; empty when it changes no attribute or the
## fitting would refuse it. Changes nothing.
func preview(action: Dictionary) -> Array[Dictionary]:
	var candidate: Fitting = FittingSlots.copy(fitting)
	var slot: String = str(action.get("slot", ""))
	var id: String = str(action.get("id", ""))
	var placed: bool = candidate.move(id, slot) == "" if str(action.get("action", "")) == HubText.ACTION_MOVE \
		else FittingSlots.put(candidate, slot, id)
	if not placed or Fitting.check(candidate, tree, profile.crafted, ship_data) != "":
		return []
	return ShipSummary.changes(summary(), _summary_of(candidate))


## The crew counted by role (`CrewGroups.of`), from the count every summary
## shares; a copy, so a caller cannot change that count.
func crew_groups() -> Array[Dictionary]:
	return crew_count().groups.duplicate(true)


## The crew's totals, counted once and kept until the crew, the profile or the
## roles change (`CrewCount.holds`, #2649).
func crew_count() -> CrewCount:
	if _crew_count == null or not _crew_count.holds(profile, roles):
		_crew_count = CrewCount.of(profile, roles)
		crew_counts += 1
	return _crew_count


## Counts the crew again on the next ask, for a profile changed from outside.
func forget_crew() -> void:
	_crew_count = null


## Tells the model which suspended run waits (`RunSaveStore`'s save), or null
## for none. The crew is counted again: another run may bring another crew.
func set_waiting(save: RunSave) -> void:
	forget_crew()
	waiting_run = save
	launch_asking = false


## Whether a suspended run waits to be resumed.
func run_waits() -> bool:
	return waiting_run != null


## The waiting run's `level` (the 1-based depth it resumes on) and `seed`, or {}.
func waiting() -> Dictionary:
	if waiting_run == null:
		return {}
	return {"level": waiting_run.next_level, "seed": waiting_run.run_seed}


## `{"resume": true}` when a suspended run waits; otherwise `NO_RUN_WAITING`.
## The caller resumes it through `RunResume`; the model changes nothing.
func resume() -> Variant:
	if waiting_run == null:
		return NO_RUN_WAITING
	return {"resume": true}


## Why the current fitting cannot start a run, or "" (`Fitting.check`).
func launch_check() -> String:
	return Fitting.check(fitting, tree, profile.crafted, ship_data)


## The starting loadout section from `Fitting.loadout`, or {} when
## `launch_check` refuses the fitting.
func launch() -> Dictionary:
	if launch_check() != "":
		return {}
	return Fitting.loadout(fitting, tree, ship_data)


func _summary_of(candidate: Fitting) -> Array[Dictionary]:
	return ShipSummary.of(ship_data, candidate, tree, profile, roles, parts.parts, crew_count())


## Copies `candidate` into the fitting when `Fitting.check` passes it; returns
## the check's reason unchanged.
func _take(candidate: Fitting) -> String:
	var reason: String = Fitting.check(candidate, tree, profile.crafted, ship_data)
	if reason != "":
		return reason
	fitting.primary = candidate.primary
	fitting.secondary = candidate.secondary
	fitting.utility = candidate.utility
	fitting.parts = candidate.parts
	return ""
