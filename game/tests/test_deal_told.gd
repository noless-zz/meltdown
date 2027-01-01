extends RefCounted

## What a deal reads of a whole crew (#3367, COOP-8, PRF-2): who tells what is worked out
## once at most, never for another crew than the one there is, and nothing is copied so
## that the original could change.

const DealPair := preload("res://tests/deal_pair.gd")
const CountingStories := preload("res://tests/counting_stories.gd")


func test_a_whole_deal_works_out_each_crew_once() -> String:
	var pair: DealPair = DealPair.new("told")
	var counting: Array[CountingStories] = [CountingStories.new(), CountingStories.new()]
	var steps: Array[DealSteps] = []
	for i: int in 2:
		steps.append(DealSteps.new(counting[i], DealPair.roles(), DealPair.components()))
		steps[i].know_crew(pair.pilots[i])
	for step: int in 4:
		pair.steps = steps[DealPair.STEP_PILOTS[step]]
		var problem: String = pair.step(step)
		if problem != "":
			return pair.done("step %d: %s" % [step + 1, problem])
	return pair.done("" if counting[0].asked == 1 and counting[1].asked == 1
		else "worked out %d and %d times" % [counting[0].asked, counting[1].asked])


func test_a_crew_that_changed_since_is_read_again() -> String:
	for change: int in 4:
		var pair: DealPair = DealPair.new("changed")
		var first: Profile = pair.pilots[0]
		pair.steps.know_crew(first)
		match change:
			0:
				first.crew.remove_at(0)
			1:
				first.story_seed += 1
			2:
				first.empty_places.append(CrewPlaces.entry(0, "surveyor"))
			3:
				first.crew[0] = {"id": "crew-9", "role": first.crew[0]["role"], "rank": 1, "story": "A. B."}
		var told: Array[String] = pair.stories.of_crew(first)
		var wanted: Dictionary = pair.miner(0, 1)
		var stay: Array[String] = told.duplicate()
		stay.remove_at(1)
		pair.deal.gives = DealGoods.of({}, [wanted])
		var problem: String = pair.step(0)
		if problem == "" and pair.stories.of_crew(first) != stay:
			problem = "the wrong miner left"
		if pair.done(problem) != "":
			return "change %d: %s" % [change, problem]
	return ""


## As at the Workbench, on the frame between the reading and the write.
func test_what_is_built_after_the_reading_stays() -> String:
	var pair: DealPair = DealPair.new("built")
	var first: Profile = pair.pilots[0]
	pair.steps.know_crew(first)
	first.spend({"scrap_alloy": 5})
	first.crafted.append("needle_gun")
	first.stats.runs_won = 7
	var problem: String = pair.step(0) + pair.restart()
	first = pair.pilots[0]
	if problem == "" and (first.crafted != ["needle_gun"] or first.stats.runs_won != 7 or first.banked != {"scrap_alloy": 1}):
		problem = "an older copy was written: %s, %s" % [first.crafted, first.banked]
	return pair.done(problem)


func test_a_copy_has_everything_and_lists_of_its_own() -> String:
	var pair: DealPair = DealPair.new("copy")
	pair.step(0)
	pair.step(1)
	for profile: Profile in pair.pilots:
		profile.crafted.append("needle_gun")
		profile.stats.runs_won = 3
		var text: String = profile.to_json()
		var copied: Profile = profile.copy()
		if copied.to_json() != text:
			return pair.done("the copy says something else")
		copied.bank({"core_glass": 1})
		copied.crafted.clear()
		copied.crew.remove_at(0)
		copied.stats.runs_won = 4
		copied.empty_places.clear()
		copied.deals.pending.clear()
		copied.deals.notes.clear()
		if profile.to_json() != text:
			return pair.done("a change to the copy changed the profile")
	pair.pilots[0].version = Profile.RANKLESS_VERSION
	return pair.done("" if pair.pilots[0].copy().version == Profile.RANKLESS_VERSION else "the copy has another version")


## A crew with miners from another pilot counts as one without, on the same short way.
func test_arrivals_add_to_the_ship_as_others_do() -> String:
	var pair: DealPair = DealPair.new("adds")
	var plain: Profile = pair.pilots[0]
	var mixed: Profile = plain.copy()
	for i: int in [0, 2]:
		mixed.crew[i] = mixed.crew[i].merged({Profile.CREW_STORY: "One. Two."})
	var problems: Array[String] = []
	if CrewBenefits.totals(mixed, DealPair.roles(), problems) != CrewBenefits.totals(plain, DealPair.roles()) or not problems.is_empty():
		return pair.done("they add something else: %s" % [problems])
	for story: Variant in ["One.\nTwo.", "One\u007f.", "Caf\u00e9. Two.", "a".repeat(CrewStories.TEXT_MAX_LENGTH + 1), 5]:
		problems.clear()
		mixed.crew[2] = mixed.crew[2].merged({Profile.CREW_STORY: story}, true)
		CrewBenefits.totals(mixed, DealPair.roles(), problems)
		if problems.size() != 1 or not problems[0].contains("story"):
			return pair.done("the story %s is not reported: %s" % [var_to_str(story), problems])
	return pair.done("")
