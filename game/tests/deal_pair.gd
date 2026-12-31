extends RefCounted

## Two pilots, each with a save on disk, and a deal between them, for the tests of
## the transfer terminal's steps (#3334, COOP-8).

const DIR: String = "user://test_deals"
const DEAL: int = 9001
const NUMBERS: Array[int] = [111, 222]
## The deal's steps in order, by the pilot whose save each writes.
const STEP_PILOTS: Array[int] = [0, 1, 0, 1]

var stores: Array[ProfileStore] = []
var pilots: Array[Profile] = []
var steps: DealSteps
var stories: CrewStories
## The deal as the first pilot sees it.
var deal: PilotDeal


func _init(tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	stories = CrewStories.shipped(roles())
	steps = DealSteps.new(stories, roles(), components())
	for i: int in 2:
		stores.append(ProfileStore.new("%s/%s_%d.json" % [DIR, tag, i]))
		var profile: Profile = Profile.new()
		profile.lasting_number = NUMBERS[i]
		profile.story_seed = 11 + i
		CrewRoster.add_rescued(profile, roles(), 11 + i, 2, 5)
		profile.bank({"scrap_alloy": 10, "cell_salts": 3 + i})
		stores[i].save(profile)
		pilots.append(profile)
	deal = PilotDeal.of(DEAL, NUMBERS[1],
		DealGoods.of({"scrap_alloy": 4, "cell_salts": 3}, [miner(0, 1), miner(0, 3)]),
		DealGoods.of({"cell_salts": 1}, [miner(1, 0)]))


static func roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


static func components() -> ComponentList:
	return ComponentList.parse(RunShip.upgrade_texts(ComponentList.COMPONENTS_DIR))


## Crew member `index` of a pilot, as a list names them.
func miner(pilot: int, index: int) -> Dictionary:
	var member: Dictionary = pilots[pilot].crew[index]
	return {"role": member["role"], "rank": Profile.rank_of(member), "story": stories.of_crew(pilots[pilot])[index]}


## Does step `index` (from 0) of the deal, or does it again.
func step(index: int) -> String:
	match index:
		0:
			return steps.set_aside(pilots[0], stores[0], deal)
		1:
			return steps.complete(pilots[1], stores[1], deal.seen_by_other(NUMBERS[0]))
		2:
			return settle(0)
	return forget(1)


func settle(pilot: int) -> String:
	return steps.settle(pilots[pilot], stores[pilot], NUMBERS[1 - pilot], pilots[1 - pilot].deals.noted_with(NUMBERS[pilot]))


func forget(pilot: int) -> String:
	var open: PilotDeal = pilots[1 - pilot].deals.pending_with(NUMBERS[pilot])
	return steps.forget_notes(pilots[pilot], stores[pilot], NUMBERS[1 - pilot], open.number if open != null else StorySeed.NONE)


## What the two do when they meet again: both settle, then both forget.
func meet() -> String:
	return settle(0) + settle(1) + forget(0) + forget(1)


## Both apps started anew: only what is on disk is left.
func restart() -> String:
	for i: int in 2:
		stores[i] = ProfileStore.new(stores[i].path)
		pilots[i] = stores[i].load_profile()
		if stores[i].message != "":
			return stores[i].message
	return ""


## Everything one save holds, sorted, with what its pending deals will bring it: what
## it gets once the other has noted the deal, and until then what it gave.
func goods(pilot: int) -> Array[String]:
	var all: Array[DealGoods] = []
	for open: PilotDeal in pilots[pilot].deals.pending:
		all.append(open.gets if pilots[1 - pilot].deals.noted_with(NUMBERS[pilot]).has(open.number) else open.gives)
	var crew: Array[Dictionary] = []
	for i: int in pilots[pilot].crew.size():
		crew.append(miner(pilot, i))
	all.append(DealGoods.of(pilots[pilot].banked, crew))
	var counts: Dictionary[String, int] = {}
	var found: Array[String] = []
	for part: DealGoods in all:
		for id: String in part.components:
			counts[id] = counts.get(id, 0) + part.components[id]
		for one: Dictionary in part.miners:
			found.append(JSON.stringify(one, "", true))
	for id: String in counts:
		for i: int in counts[id]:
			found.append(id)
	found.sort()
	return found


## The goods of both saves together.
func total() -> Array[String]:
	var both: Array[String] = goods(0) + goods(1)
	both.sort()
	return both


func texts() -> Array[String]:
	return [pilots[0].to_json(), pilots[1].to_json()]


func files() -> Array[String]:
	return [FileAccess.get_file_as_string(stores[0].path), FileAccess.get_file_as_string(stores[1].path)]


## Removes the files and passes `problem` on.
func done(problem: String) -> String:
	for store: ProfileStore in stores:
		DirAccess.remove_absolute(store.path)
		DirAccess.remove_absolute(store.temp_path())
	return problem
