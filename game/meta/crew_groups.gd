class_name CrewGroups
extends RefCounted

## The crew counted by role for Crew Quarters (CRW-1, CRW-2, #1336), so three
## Cargo Riggers read as one row with the total they give, not three equal rows.
## Each role names one benefit (`CrewRoles`), so grouping by role groups by
## benefit too. The total is what a run gets: the role's summed amount, each
## member's raised by their rank (CRW-4), rounded and clamped
## to its stat's cap as `CrewBenefits.totals` clamps it; `capped` says so.


## One entry per role in the order its first member joined: `role`, `role_name`
## ("" when the roles file does not know it), `count`, `stat`, `each` (what one
## member of rank 1 adds), `total` (clamped), `capped` and `ranks` (#2715): how
## many members hold each rank, rank 1 first, as long as the highest rank held,
## so it adds up to `count`; an entry without a rank is rank 1, and one over the
## ranks file's last counts as the last, as `CrewRanks` scales it and the tavern
## shows it. An unknown role keeps its
## id with stat "" and amounts 0, so the hub can still list it. `ranks` is the
## shipped file's when null.
static func of(profile: Profile, roles: CrewRoles, ranks: CrewRanks = null) -> Array[Dictionary]:
	var known: CrewRanks = ranks if ranks != null else CrewRanks.shipped()
	var top: int = maxi(known.count(), 1)
	var groups: Array[Dictionary] = []
	var by_role: Dictionary[String, Dictionary] = {}
	for member: Dictionary in profile.crew:
		var role: String = str(member.get(Profile.CREW_ROLE, ""))
		var group: Dictionary
		if by_role.has(role):
			group = by_role[role]
		else:
			group = {
				"role": role,
				"role_name": roles.role_name(role),
				"count": 0,
				"stat": roles.benefit_stat(role),
				"each": roles.benefit_amount(role),
				"ranks": [] as Array[int],
			}
			by_role[role] = group
			groups.append(group)
		var rank: int = clampi(Profile.rank_of(member), 1, top)
		var held: Array[int] = group["ranks"]
		if held.size() < rank:
			held.resize(rank)
		held[rank - 1] += 1
	for group: Dictionary in groups:
		# Each rank's amount is scaled once and multiplied by how many hold it:
		# whole hundredths, so the sum is the one member by member gave, and the
		# walk does no scaling per miner (#2715 counts ranks at no extra cost).
		var held: Array[int] = group["ranks"]
		var hundredths: int = 0
		var each: int = group["each"]
		for i: int in held.size():
			if held[i] > 0:
				hundredths += known.scaled(each, i + 1) * held[i]
			group["count"] = int(group["count"]) + held[i]
		var summed: int = CrewRanks.rounded(hundredths)
		var cap: int = roles.cap(group["stat"]) if roles.has_role(group["role"]) else summed
		group["total"] = mini(summed, cap)
		group["capped"] = summed > cap
	return groups
