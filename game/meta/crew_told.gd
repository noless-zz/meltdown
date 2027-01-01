class_name CrewTold
extends RefCounted

## What every miner of a crew tells, kept with the crew it was worked out for (#3367,
## COOP-8, PRF-2): `CrewStories.of_crew` takes milliseconds for 1000 miners, and a deal
## has to know it in the same frame as it writes the save.

## Each miner's story, in crew order.
var stories: Array[String] = []

var _seed: int = StorySeed.NONE
var _crew: Array[Dictionary] = []
var _empty_places: Array[Dictionary] = []


static func of(profile: Profile, from: CrewStories) -> CrewTold:
	var told: CrewTold = CrewTold.new()
	told.stories = from.of_crew(profile)
	told._seed = profile.story_seed
	# Copies, as the profile's own lists change with the next deal or rescue.
	told._crew = profile.crew.duplicate()
	told._empty_places = profile.empty_places.duplicate()
	return told


## Whether `profile`'s miners tell just this: everything that decides a story is as it was.
func fits(profile: Profile) -> bool:
	return _seed == profile.story_seed and _crew == profile.crew and _empty_places == profile.empty_places


## For each kind in `miners`, by `key_of`: the indexes in the crew of `profile`, which
## this fits, of those who are like it, lowest first.
func alike(profile: Profile, miners: Array[Dictionary]) -> Dictionary[Array, Array]:
	var found: Dictionary[Array, Array] = {}
	var asked: Dictionary[String, bool] = {}
	for miner: Dictionary in miners:
		found[key_of(miner, miner[Profile.CREW_STORY])] = []
		asked[miner[Profile.CREW_STORY]] = true
	for i: int in stories.size():
		if asked.has(stories[i]):
			var key: Array = key_of(profile.crew[i], stories[i])
			if found.has(key):
				found[key].append(i)
	return found


## What both pilots see of `miner`, who tells `story`.
static func key_of(miner: Dictionary, story: String) -> Array:
	return [String(miner[Profile.CREW_ROLE]), Profile.rank_of(miner), story]
