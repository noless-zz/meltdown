class_name BaseCardFit
extends RefCounted

## Makes a `BaseCard` small enough to send (#3371, COOP-7, MP-11): a base can be
## visited however many miners were handed over. What does not fit is left out of
## the stories alone, and a miner without theirs tells none rather than another's.
##
## A story from another base goes first. Only when the crew and its empty places
## alone are too much, which takes more than 3000 of both, do the pilot's own miners
## tell none either: without the empty places they would tell wrong ones.

## The card to send, which is the given one when all of it fits.
var card: BaseCard = null
## `card` as `BaseCardBytes` writes it. Over the size only for a crew that is too
## many without a single story; empty for a card that cannot be written.
var bytes: PackedByteArray = PackedByteArray()
## How many miners tell their story at home but not on `card`.
var left_out: int = 0


## `whole` in at most `size` bytes. It is not changed.
static func of(whole: BaseCard, size: int) -> BaseCardFit:
	var fit: BaseCardFit = BaseCardFit.new()
	fit._take(whole)
	if whole.error != "" or (not fit.bytes.is_empty() and fit.bytes.size() <= size):
		return fit
	fit._take(_without_brought(whole))
	if fit.bytes.size() > size:
		fit._take(_without_any(whole))
		fit.left_out = whole.crew_roles.size() - whole.brought.size()
	fit._add_stories(whole.brought, size)
	return fit


func _take(next: BaseCard) -> void:
	card = next
	bytes = BaseCardBytes.write(next)


## Gives back as many of the stories in `brought` as there is room for: first those
## that go by number, then each in the order of the crew if it still fits.
func _add_stories(brought: Dictionary[int, String], size: int) -> void:
	var tellers: Dictionary[String, Array] = {}
	for miner: int in brought:
		if brought[miner] != "":
			tellers.get_or_add(brought[miner], []).append(miner)
	var named: Array[String] = CrewStories.named()
	var stories: Array = tellers.keys().filter(func(story: String) -> bool: return named.has(story))
	var by_number: int = stories.size()
	stories.append_array(tellers.keys().filter(func(story: String) -> bool: return not named.has(story)))
	# Miners who tell a story are of other kinds than those who tell none.
	var room: int = size - bytes.size() - _kinds_to_come(tellers)
	var written_out: int = 0
	for i: int in stories.size():
		var miners: Array = tellers[stories[i]]
		var cost: int = miners.size() + (0 if i < by_number else 1 + String(stories[i]).length())
		if cost > room or (i >= by_number and written_out == BaseCardBytes.STORIES_MAX):
			left_out += miners.size()
			continue
		room -= cost
		written_out += 0 if i < by_number else 1
		for miner: int in miners:
			card.brought[miner] = stories[i]
	_take(card)


## The most bytes the kinds of the miners in `tellers` can add.
func _kinds_to_come(tellers: Dictionary[String, Array]) -> int:
	var kinds: Dictionary[Array, bool] = {}
	for story: String in tellers:
		for miner: int in tellers[story]:
			kinds[[card.crew_roles[miner], card.crew_ranks[miner]]] = true
	return kinds.size() * BaseCardBytes.KIND_BYTES


static func _without_brought(whole: BaseCard) -> BaseCard:
	var next: BaseCard = whole.copy()
	for miner: int in next.brought:
		next.brought[miner] = ""
	return next


static func _without_any(whole: BaseCard) -> BaseCard:
	var next: BaseCard = whole.copy()
	next.empty_places.clear()
	for miner: int in next.crew_roles.size():
		next.brought[miner] = ""
	return next
