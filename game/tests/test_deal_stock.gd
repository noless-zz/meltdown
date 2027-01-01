extends RefCounted

## What a pilot has to hand over at the transfer terminal (#3337, COOP-8, CRW-3): counted by
## kind, with what an unsettled deal has set aside beside it; the miner who joined last
## goes first and takes their own story along; and a change in the save is noticed.

const ROLES: String = CrewRoles.ROLES_FILE


static func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(ROLES))


static func _components() -> ComponentList:
	return HubShipped.components(ComponentList.COMPONENTS_DIR)


## Surveyors of rank 2 at places 0, 2 and 4, others between them.
static func _profile() -> Profile:
	var profile: Profile = Profile.new()
	profile.story_seed = 9
	for i: int in 5:
		profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: "surveyor" if i % 2 == 0 else "shield_tech",
			Profile.CREW_RANK: 2})
	profile.bank({"scrap_alloy": 7})
	return profile


static func _stories(profile: Profile) -> Dictionary[String, String]:
	var told: Array[String] = CrewStories.shipped(_roles()).of_crew(profile)
	var by_id: Dictionary[String, String] = {}
	for i: int in told.size():
		by_id[profile.crew[i][Profile.CREW_ID]] = told[i]
	return by_id


func test_every_kind_is_there_with_how_many() -> String:
	var profile: Profile = _profile()
	profile.deals.pending.append(PilotDeal.of(5, 6, DealGoods.of({"scrap_alloy": 3},
		[{"role": "surveyor", "rank": 2, "story": "A. B."}]), DealGoods.new()))
	var stock: DealStock = DealStock.of(profile, _roles(), _components())
	if stock.kinds.size() != 4 + 4 * 4:
		return "%d kinds" % stock.kinds.size()
	for want: Array in [["scrap_alloy:0", 7, 3], ["core_glass:0", 0, 0], ["surveyor:2", 3, 1], ["surveyor:1", 0, 0], ["shield_tech:2", 2, 0]]:
		var kind: Dictionary = stock.kind(want[0])
		if kind.is_empty() or kind["have"] != want[1] or kind["aside"] != want[2]:
			return "%s: %s" % [want, kind]
	return "" if stock.kind("surveyor:2")["name"] == "Surveyor" and stock.kind("nobody:1").is_empty() else "the names are wrong"


func test_the_last_to_join_go_first_and_keep_their_stories() -> String:
	var profile: Profile = _profile()
	var stories: Dictionary[String, String] = _stories(profile)
	profile.crew[2][Profile.CREW_STORY] = "I came from afar. It was dark."
	var goods: DealGoods = DealStock.of(profile, _roles(), _components()).goods({"surveyor:2": 2, "scrap_alloy:0": 9}, stories)
	if goods.components != {"scrap_alloy": 7}:
		return "more components than there are: %s" % goods.components
	var told: Array = goods.miners.map(func(miner: Dictionary) -> String: return miner["story"])
	return "" if told == [stories["crew-5"], "I came from afar. It was dark."] else "they go with %s" % [told]


## The list two headsets compare must not depend on the order the pilot pressed in.
func test_the_same_counts_give_the_same_goods() -> String:
	var profile: Profile = _profile()
	var stock: DealStock = DealStock.of(profile, _roles(), _components())
	var one: DealGoods = stock.goods({"surveyor:2": 1, "shield_tech:2": 2, "scrap_alloy:0": 1}, _stories(profile))
	var two: DealGoods = stock.goods({"scrap_alloy:0": 1, "shield_tech:2": 2, "surveyor:2": 1}, _stories(profile))
	if one.to_dict() != two.to_dict():
		return "%s, then %s" % [one.to_dict(), two.to_dict()]
	var counts: Dictionary[String, int] = DealStock.counts_of(one.components, one.miners)
	return "" if counts == {"scrap_alloy:0": 1, "surveyor:2": 1, "shield_tech:2": 2} else "the counts come back as %s" % counts


func test_what_changes_the_stock_changes_its_sign() -> String:
	var changes: Array[Callable] = [func(profile: Profile) -> void: profile.bank({"core_glass": 1}),
		func(profile: Profile) -> void: profile.crew.pop_back(),
		func(profile: Profile) -> void: profile.crew[-1] = {Profile.CREW_ID: "crew-5", Profile.CREW_ROLE: "surveyor",
			Profile.CREW_RANK: 2, Profile.CREW_STORY: "A. B."},
		func(profile: Profile) -> void: profile.deals.pending.append(PilotDeal.of(5, 6, DealGoods.new(), DealGoods.new()))]
	for i: int in changes.size():
		var profile: Profile = _profile()
		var before: String = DealStock.sign_of(profile, _components())
		if before != DealStock.sign_of(profile, _components()):
			return "the sign changes by itself"
		changes[i].call(profile)
		if before == DealStock.sign_of(profile, _components()):
			return "change %d is not noticed" % i
	return ""
