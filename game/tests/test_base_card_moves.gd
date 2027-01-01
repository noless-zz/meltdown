extends RefCounted

## The base card of a pilot whose miners went to another base or came from one
## (#3333, COOP-7, COOP-8): a visitor reads what the pilot reads at home.

const Cards := preload("res://tests/test_base_card.gd")
const Handover := preload("res://tests/test_crew_handover.gd")


## `miners` in the crew, after `moved` of the pilot's own left and as many came.
static func _profile(miners: int, moved: int) -> Profile:
	var profile: Profile = Cards._profile(miners)
	var leaving: Array[int] = []
	var coming: Array[int] = []
	for i: int in moved:
		@warning_ignore("integer_division")
		leaving.append(i * (miners / moved))
		coming.append(i)
	var problem: String = Handover._move(profile, Handover._pilot(5, 0), leaving)
	if problem == "":
		problem = Handover._move(Handover._pilot(77, moved), profile, coming)
	if problem != "" or profile.crew.size() != miners:
		push_error("no crew to test with: %s" % problem)
	return profile


static func _card(miners: int, moved: int) -> BaseCard:
	return BaseCard.of(_profile(miners, moved), Cards._fitting(), Cards._roles())


func test_a_visitor_reads_the_stories_told_at_home() -> String:
	var stories: CrewStories = Handover._stories()
	for sizes: Array in [[3, 3], [9, 2], [150, 20]]:
		var profile: Profile = _profile(sizes[0], sizes[1])
		var card: BaseCard = BaseCard.of(profile, Cards._fitting(), Cards._roles())
		var back: BaseCard = Cards._read(BaseCardBytes.write(card))
		if back.error != "" or not back.equals(card):
			return "%s: %s" % [sizes, back.error if back.error != "" else "another card"]
		var home: Array[String] = stories.of_crew(profile)
		if back.brought.size() != sizes[1] or back.empty_places.size() != sizes[1] or home.has(""):
			return "%s: %d brought, %d empty places" % [sizes, back.brought.size(), back.empty_places.size()]
		# As a card says it, and as the visited room reads it (`HubStories.open`).
		if back.stories(stories) != home or stories.of_crew(HubVisitText.profile_of(back)) != home:
			return "%s: other stories than at home" % [sizes]
	return ""


func test_a_card_is_a_copy() -> String:
	var profile: Profile = _profile(9, 2)
	var before: String = profile.to_json()
	var card: BaseCard = BaseCard.of(profile, Cards._fitting(), Cards._roles())
	card.empty_places[0]["role"] = "changed"
	card.brought.clear()
	return "" if profile.to_json() == before else "the profile changed"


## 20 stories of the greatest length, all different, are more than any shipped ones.
func test_a_crew_of_1000_with_20_of_each_fits_in_the_lobby() -> String:
	var card: BaseCard = _card(1000, 20)
	var number: int = 0
	for miner: int in card.brought:
		card.brought[miner] = ("%d. " % number).rpad(CrewStories.TEXT_MAX_LENGTH - 1, "a") + "."
		number += 1
	var bytes: PackedByteArray = BaseCardBytes.write(card)
	if bytes.is_empty() or bytes.size() > CoopLobbyCards.MAX_BYTES:
		return "%d bytes, at most %d fit" % [bytes.size(), CoopLobbyCards.MAX_BYTES]
	return "" if Cards._read(bytes).equals(card) else "another card"


func test_no_card_with_an_empty_place_that_cannot_be_read() -> String:
	var profile: Profile = _profile(9, 2)
	profile.empty_places[1]["role"] = "cook"
	if not BaseCard.of(profile, Cards._fitting(), Cards._roles()).error.contains("cook"):
		return "an unknown role was taken"
	profile.empty_places[1] = CrewPlaces.entry(900, "surveyor")
	return "" if BaseCard.of(profile, Cards._fitting(), Cards._roles()).error.contains("900") else "a place outside the crew was taken"


func test_more_stories_than_a_byte_counts_are_not_written() -> String:
	var card: BaseCard = Cards._card(300)
	for miner: int in BaseCardBytes.STORIES_MAX + 1:
		card.brought[miner] = "Story %d. The end." % miner
	if not BaseCardBytes.write(card).is_empty():
		return "one story too many was written"
	card.brought[BaseCardBytes.STORIES_MAX] = card.brought[0]
	return "" if Cards._read(BaseCardBytes.write(card)).equals(card) else "as many as a byte counts were not"


func test_places_and_stories_outside_the_crew_are_not_written() -> String:
	var cases: Dictionary[String, BaseCard] = {}
	for what: String in ["a place outside", "places out of order", "a story of nobody"]:
		cases[what] = _card(9, 2)
	cases["a place outside"].empty_places[1]["place"] = 9
	cases["places out of order"].empty_places.reverse()
	cases["a story of nobody"].brought[9] = "One. Two."
	for what: String in cases:
		if not BaseCardBytes.write(cases[what]).is_empty():
			return "%s was written" % what
	return ""


## Each number is counted from the end, where the last bytes are: what the empty
## place's kind is made of (3), no stories (1), how many places (4), and both of them;
## for a story, how many places (4), three of them, and its number.
func test_wrong_places_and_stories_are_refused() -> String:
	var gone: PackedByteArray = BaseCardBytes.write(_one_gone())
	var told: PackedByteArray = BaseCardBytes.write(_told("One. Two."))
	var messages: Array[String] = [
		Cards._refused(_with(gone, -10, 9), "role 10 of 1"),
		Cards._refused(_with(gone, -9, 1), "the highest is 0"),
		Cards._refused(_with(gone, -8, 4), "a place holds 4"),
		Cards._refused(_with(gone, -1, 2), "place 2 is of kind 3 of 2"),
		Cards._refused(_with(told, -1, CrewStories.NAMED + 1), "story %d of %d" % [CrewStories.NAMED + 2, CrewStories.NAMED + 1]),
		Cards._refused(_with(told, -1, 255), "story 256 of"),
		Cards._refused(told.slice(0, -1), "1 miners brought a story but 0 bytes"),
		Cards._refused(BaseCardBytes.write(_told("a".repeat(121))), "at most 120"),
		Cards._refused(Cards._swapped(told, "One. Two.", "One.\nTwo."), "character 10"),
	]
	for message: String in messages:
		if message != "":
			return message
	return ""


static func _with(bytes: PackedByteArray, at: int, value: int) -> PackedByteArray:
	var changed: PackedByteArray = bytes.duplicate()
	changed[at] = value
	return changed


static func _one_gone() -> BaseCard:
	var card: BaseCard = Cards._card(1)
	card.empty_places = [CrewPlaces.entry(1, card.crew_roles[0])]
	return card


static func _told(story: String) -> BaseCard:
	var card: BaseCard = Cards._card(3)
	card.brought[2] = story
	return card


func test_bytes_cut_short_or_damaged_never_crash() -> String:
	var bytes: PackedByteArray = BaseCardBytes.write(_card(9, 3))
	for size: int in bytes.size():
		var message: String = Cards._refused(bytes.slice(0, size), "")
		if message != "":
			return "%d of %d bytes: %s" % [size, bytes.size(), message]
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 3333
	var refused: int = 0
	for _i: int in 1500:
		var damaged: PackedByteArray = bytes.duplicate()
		for _j: int in random.randi_range(1, 3):
			damaged[random.randi_range(0, damaged.size() - 1)] = random.randi_range(0, 255)
		var card: BaseCard = Cards._read(damaged)
		if card.error != "":
			refused += 1
		elif not Cards._read(BaseCardBytes.write(card)).equals(card):
			return "a card that was accepted does not survive its own bytes"
	return "" if refused > 200 else "only %d of 1500 were refused" % refused
