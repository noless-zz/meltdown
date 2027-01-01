class_name BaseCardPlaces
extends RefCounted

## The crew of a `BaseCard` and its empty places as one row, the way
## `BaseCardBytes` sends them (#3371, COOP-7): the crew in its order, and each
## miner who left before the first of the pilot's own who came after them.

## What is in a place: a miner of the pilot's own, whose story the seed decides, one
## who brought a story, one who tells none here, or nobody any more.
const OWN: int = 0
const TOLD: int = 1
const SILENT: int = 2
const GONE: int = 3


## Every place of `card` in order, each as role, rank, what is there and the story.
static func of(card: BaseCard) -> Array[Array]:
	var places: Array[Array] = []
	var gone: int = 0
	var own: int = 0
	for i: int in card.crew_roles.size() + 1:
		var at_end: bool = i == card.crew_roles.size()
		if at_end or not card.brought.has(i):
			while gone < card.empty_places.size() and (at_end or card.empty_places[gone][CrewPlaces.PLACE] == own + gone):
				places.append([card.empty_places[gone][CrewPlaces.ROLE], 0, GONE, ""])
				gone += 1
			own += 1
		if not at_end:
			var story: String = card.brought.get(i, "")
			var what: int = OWN if not card.brought.has(i) else SILENT if story == "" else TOLD
			places.append([card.crew_roles[i], card.crew_ranks[i], what, story])
	return places
