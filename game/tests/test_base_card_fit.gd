extends RefCounted

## A pilot's base card fits in a lobby however many miners were handed over (#3371,
## COOP-7, COOP-8, CRW-5): known stories go by number, and what has no room is left out.

const Cards := preload("res://tests/test_base_card.gd")
const Moves := preload("res://tests/test_base_card_moves.gd")
const Handover := preload("res://tests/test_crew_handover.gd")
const SIZE: int = CoopLobbyCards.MAX_BYTES
## Of the stories a card names by number, one to a line.
const NAMED_SHA256: String = "315b8d41cdc4747df0f1a9a98b6567431bebc3e4e5b0f59784b0fa70e8552d65"


## Every headset with this card version has to know the same stories by the same numbers.
func test_the_stories_named_by_number_are_the_ones_of_this_version() -> String:
	var named: Array[String] = CrewStories.named()
	if named.size() != CrewStories.NAMED or named != Handover._stories().texts.slice(0, CrewStories.NAMED):
		return "%d stories are named" % named.size()
	var now: String = "\n".join(named).sha256_text()
	return "" if now == NAMED_SHA256 else "the first %d stories have changed: raise BaseCardBytes.VERSION, then put %s here" % [
		CrewStories.NAMED, now]


func test_a_crew_of_1000_with_200_of_each_and_every_shipped_story_fits_whole() -> String:
	var named: Array[String] = CrewStories.named()
	var profile: Profile = _profile(1000, 200, func(i: int) -> String: return named[i % named.size()])
	var card: BaseCard = _card_of(profile)
	var fit: BaseCardFit = BaseCardFit.of(card, SIZE)
	if fit.bytes.is_empty() or fit.bytes.size() > SIZE or fit.left_out != 0 or not fit.card.equals(card):
		return "%d bytes, %d left out" % [fit.bytes.size(), fit.left_out]
	if card.empty_places.size() != 200 or card.brought.size() != 200:
		return "%d empty places, %d brought" % [card.empty_places.size(), card.brought.size()]
	var home: Array[String] = Handover._stories().of_crew(profile)
	var back: BaseCard = Cards._read(fit.bytes)
	if home.has("") or back.error != "" or back.stories(Handover._stories()) != home:
		return "a visitor reads other stories: %s" % back.error
	return ""


func test_a_story_not_in_the_file_arrives_as_text() -> String:
	var strange: String = "I come from a later build. You have never read this."
	var known: String = CrewStories.named()[7]
	var card: BaseCard = _card_of(_profile(9, 2, func(i: int) -> String: return [strange, known][i]))
	var fit: BaseCardFit = BaseCardFit.of(card, SIZE)
	var text: String = fit.bytes.hex_encode()
	if not text.contains(strange.to_ascii_buffer().hex_encode()) or text.contains(known.to_ascii_buffer().hex_encode()):
		return "the strange story is not written out, or the known one is"
	if not Cards._read(fit.bytes).equals(card):
		return "another card"
	# A headset whose own file is broken: the text is still shown, the number is nobody else's story.
	var back: BaseCard = BaseCardBytes.read(fit.bytes, Cards._roles(), Cards.FittingTests._tree(), null, [] as Array[String])
	return "" if back.error == "" and back.brought.values() == [strange, ""] else "without a file: %s %s" % [back.error, back.brought]


func test_stories_without_room_are_left_out_and_the_rest_stay() -> String:
	var named: Array[String] = CrewStories.named()
	# The last of them are known ones, which go first all the same.
	var profile: Profile = _profile(1000, 200, func(i: int) -> String: return _long(i) if i < 100 else named[i % named.size()])
	var before: String = profile.to_json()
	var card: BaseCard = _card_of(profile)
	if BaseCardBytes.write(card).size() <= SIZE:
		return "it would fit whole, so this proves nothing"
	var fit: BaseCardFit = BaseCardFit.of(card, SIZE)
	if profile.to_json() != before or not card.equals(_card_of(profile)):
		return "the whole card changed"
	# Another long story would not have gone in.
	if fit.bytes.size() > SIZE or fit.bytes.size() < SIZE - 200:
		return "%d bytes" % fit.bytes.size()
	var home: Array[String] = Handover._stories().of_crew(profile)
	var back: BaseCard = Cards._read(fit.bytes)
	if not back.equals(fit.card):
		return "another card than was sent: %s" % back.error
	var visited: Array[String] = Handover._stories().of_crew(HubVisitText.profile_of(back))
	var silent: int = 0
	for i: int in home.size():
		if visited[i] == "" and not named.has(home[i]):
			silent += 1
		elif visited[i] != home[i]:
			return "miner %d tells \"%s\", at home \"%s\"" % [i + 1, visited[i], home[i]]
	return "" if silent == fit.left_out and silent > 0 and silent < 100 else "%d tell none, %d were left out" % [silent, fit.left_out]


## Whatever room is left over, down to the byte, and with miners of many kinds.
func test_no_size_is_gone_over() -> String:
	var card: BaseCard = _card_of(_profile(40, 20, _long))
	for size: int in range(1200, 1200 + CrewStories.TEXT_MAX_LENGTH + 2):
		var fit: BaseCardFit = BaseCardFit.of(card, size)
		if fit.bytes.size() > size or fit.left_out == 0 or fit.left_out == 20:
			return "%d bytes of %d, %d left out" % [fit.bytes.size(), size, fit.left_out]
	return ""


## Crew and empty places alone are too much: nobody tells a wrong story.
func test_a_crew_too_large_for_its_empty_places_still_has_a_card() -> String:
	var card: BaseCard = Cards._card(3500)
	card.brought[3499] = CrewStories.named()[3]
	for place: int in 700:
		card.empty_places.append(CrewPlaces.entry(place * 2, "surveyor"))
	var fit: BaseCardFit = BaseCardFit.of(card, SIZE)
	var back: BaseCard = Cards._read(fit.bytes)
	if back.error != "" or fit.bytes.size() > SIZE or back.crew_roles != card.crew_roles or back.crew_ranks != card.crew_ranks:
		return "%d bytes: %s" % [fit.bytes.size(), back.error]
	var told: Array[String] = back.stories(Handover._stories())
	if told.count("") != 3499 or told[3499] != CrewStories.named()[3] or fit.left_out != 3499:
		return "%d tell none, %d were left out" % [told.count(""), fit.left_out]
	return ""


## More different short stories than a byte counts.
func test_more_stories_than_can_be_numbered_are_left_out() -> String:
	var card: BaseCard = Cards._card(300)
	for miner: int in BaseCardBytes.STORIES_MAX + 5:
		card.brought[miner] = "%d." % miner
	var fit: BaseCardFit = BaseCardFit.of(card, SIZE)
	return "" if fit.left_out == 5 and Cards._read(fit.bytes).equals(fit.card) else "%d left out, %d bytes" % [fit.left_out, fit.bytes.size()]


func test_a_card_that_cannot_be_made_stays_one() -> String:
	var fit: BaseCardFit = BaseCardFit.of(BaseCard.failed("no crew"), SIZE)
	return "" if fit.bytes.is_empty() and fit.left_out == 0 and fit.card.error == "no crew" else "it has %d bytes" % fit.bytes.size()


## `Moves._profile`, where newcomer number i tells `story.call(i)`.
static func _profile(miners: int, moved: int, story: Callable) -> Profile:
	var profile: Profile = Moves._profile(miners, moved)
	for i: int in moved:
		profile.crew[miners - moved + i][Profile.CREW_STORY] = story.call(i)
	return profile


static func _card_of(profile: Profile) -> BaseCard:
	return BaseCard.of(profile, Cards._fitting(), Cards._roles())


static func _long(number: int) -> String:
	return ("%d. " % number).rpad(CrewStories.TEXT_MAX_LENGTH - 1, "a") + "."
