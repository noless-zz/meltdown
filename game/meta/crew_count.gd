class_name CrewCount
extends RefCounted

## What the ship summary and the Crew page need to know of the whole crew,
## worked out once (#2649, PRF-2, CRW-2): the capped benefit totals and the
## crew by role, with each role's ranks (#2715). With 1000 rescued miners the
## count takes about 1.4 ms headless on the desktop (#2727 and #2715 made it a
## single walk each; it was 7 ms when this was written), and the Fitting Bay's
## rows need a summary for the ship as it is and two for each candidate part,
## so each set of rows would count the same crew three times. `HubModel` keeps one of these and hands it to every summary.
##
## It is for one profile's crew as it was when counted; `holds` says whether it
## still is. Miners only ever join at the end (`CrewRoster.add_rescued`,
## `CrewHandover.receive`), so the length and the last entry show every change
## without reading the list: a crew that gave one miner and got one is as long as
## before but ends in another entry (#3333). An entry edited in place
## does not show: `HubText.move(0)`, for a model changed from outside, counts again.
## Reads the profile and changes nothing (MP-2).

## `CrewBenefits.totals`; {} without a profile or readable roles.
var totals: Dictionary = {}
## `CrewGroups.of`; empty without a profile or roles.
var groups: Array[Dictionary] = []

var _profile: Profile = null
var _roles: CrewRoles = null
## The list counted, held to tell another one from it; never read again.
var _crew: Array[Dictionary] = []
var _size: int = 0
## The last entry counted, {} for no crew; held for the same reason as the list.
var _last: Dictionary = {}


static func of(profile: Profile, roles: CrewRoles) -> CrewCount:
	var count: CrewCount = CrewCount.new()
	count._profile = profile
	count._roles = roles
	if profile == null or roles == null:
		return count
	count._crew = profile.crew
	count._size = profile.crew.size()
	if count._size > 0:
		count._last = profile.crew[-1]
	count.groups = CrewGroups.of(profile, roles)
	if roles.error == "":
		count.totals = CrewBenefits.totals(profile, roles)
	return count


## Whether this is still the count of `profile`'s crew under `roles`.
func holds(profile: Profile, roles: CrewRoles) -> bool:
	return is_same(profile, _profile) and is_same(roles, _roles) \
		and (profile == null or roles == null or _same_crew(profile.crew))


func _same_crew(crew: Array[Dictionary]) -> bool:
	return is_same(crew, _crew) and crew.size() == _size and (_size == 0 or is_same(crew[-1], _last))
