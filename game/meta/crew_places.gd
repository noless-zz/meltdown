class_name CrewPlaces
extends RefCounted

## The places in a crew of the miners who went to another pilot (#3333, COOP-8,
## CRW-5, decision record 0031). A story depends on the place a miner has among
## everyone this pilot ever rescued, so whoever leaves keeps theirs, empty, and
## those who stay keep their stories.
##
## Places count from 0 and only the pilot's own rescues have one, in the order
## they were rescued. A miner from another base brought their story along and has
## none. An entry is `{"place": int, "role": String}`; the list is in the order of
## the places. Only the stories read it.

const PLACE: String = "place"
const ROLE: String = "role"
const KEYS: Array[String] = [PLACE, ROLE]


static func entry(place: int, role: String) -> Dictionary:
	return {PLACE: place, ROLE: role}


## What is wrong with `value` as the empty places of a crew with `own` rescues of
## its own still in it; "" when nothing is. Whether a role exists is not asked.
static func problem(value: Variant, own: int) -> String:
	if typeof(value) != TYPE_ARRAY:
		return "must be a list of empty places"
	var entries: Array = value
	var last: int = -1
	for i: int in entries.size():
		var label: String = "entry %d" % (i + 1)
		if typeof(entries[i]) != TYPE_DICTIONARY:
			return "%s must be an object with \"%s\" and \"%s\"" % [label, PLACE, ROLE]
		var gone: Dictionary = entries[i]
		for key: Variant in gone:
			if not KEYS.has(str(key)):
				return "%s has unknown key \"%s\"" % [label, str(key)]
		if not Profile.whole_number(gone.get(PLACE)) or float(gone[PLACE]) < 0.0:
			return "%s: key \"%s\" must be a whole number of at least 0" % [label, PLACE]
		if typeof(gone.get(ROLE)) != TYPE_STRING or String(gone[ROLE]).is_empty():
			return "%s: key \"%s\" must be a non-empty string" % [label, ROLE]
		if int(gone[PLACE]) <= last:
			return "%s: key \"%s\" is %d, must be more than the %d before it" % [label, PLACE, int(gone[PLACE]), last]
		last = int(gone[PLACE])
	# In order and each once, so the last one being inside means they all are.
	if last >= own + entries.size():
		return "entry %d: key \"%s\" is %d, but there are only %d places" % [
			entries.size(), PLACE, last, own + entries.size()]
	return ""


## A copy of `entries`, which `problem` found nothing wrong with, with whole
## numbers as such: JSON gives them as floats.
static func read(entries: Array) -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	for gone: Dictionary in entries:
		places.append(entry(int(gone[PLACE]), String(gone[ROLE])))
	return places


## The role of every place: `own` are those of the miners still there, in order.
static func all_roles(own: Array[String], empty_places: Array[Dictionary]) -> Array[String]:
	var roles: Array[String] = own.duplicate()
	# Lowest place first, so each is put in where it ends up.
	for gone: Dictionary in empty_places:
		roles.insert(int(gone[PLACE]), String(gone[ROLE]))
	return roles


## The place of each of the `own` miners still there, in order.
static func of_own(own: int, empty_places: Array[Dictionary]) -> Array[int]:
	var empty: Dictionary[int, bool] = {}
	for gone: Dictionary in empty_places:
		empty[int(gone[PLACE])] = true
	var places: Array[int] = []
	var place: int = 0
	while places.size() < own:
		if not empty.has(place):
			places.append(place)
		place += 1
	return places
