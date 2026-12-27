class_name CoopShaftVote
extends RefCounted

## The team's vote for its next shaft (#3151, decision record 0024, RUN-1,
## MP-1, MP-2). Every pilot in the game has one vote and may change it until the
## choice is made: when all have voted, or when `wait` runs out after the first
## vote. Most votes win; equal votes are drawn by lot from the run seed and the
## level's index, so the same votes always give the same shaft (ARC-2).
##
## Only the host counts (`CoopRun.count_votes`). A joiner's copy holds what the
## host last told it (`hear`), for the panel to show. No nodes, sockets or
## clock: votes, pilots and time are handed in.

## Keeps the lot apart from the draws of `RunPlan` and `ShaftOffer`, which mix the same seed.
const LOT_SALT: int = 0x5EED3151

## Each pilot's vote by ship, in the order in which they came to it.
var votes: Dictionary[int, String] = {}
## Whole seconds left to vote, rounded up; -1 while nobody has voted.
var seconds_left: int = -1
## Whether the choice made was a draw by lot between equal votes.
var tied: bool = false
var wait: CoopTeamWait = CoopTeamWait.new()


## `ship`'s pilot votes for `kind`, in place of their earlier vote.
func cast(ship: int, kind: String) -> void:
	if votes.get(ship, "") == kind:
		return
	votes.erase(ship)  # So that a changed vote goes to the end of the order.
	votes[ship] = kind


## Host: counts the votes of the `pilots` in the game at `now_msec`. Returns the
## shaft chosen from `offer`, or "" while the vote still runs. A pilot who is no
## longer in the game has no vote; one who comes back may vote again.
func count(pilots: Array[int], now_msec: int, offer: Array[String], run_seed: int, level_index: int) -> String:
	for ship: int in votes.keys():
		if not pilots.has(ship):
			votes.erase(ship)
	var over: bool = wait.over(votes.keys(), pilots, now_msec)
	seconds_left = ceili(wait.left_msec / 1000.0) if wait.left_msec >= 0 else -1
	if not over:
		return ""
	var best: Array[String] = leaders(offer)
	tied = best.size() > 1
	return draw(best, run_seed, level_index)


## The shafts of `offer` with the most votes, in its order; empty without a vote.
func leaders(offer: Array[String]) -> Array[String]:
	var best: Array[String] = []
	var most: int = 1
	for kind: String in offer:
		var number: int = votes_for(kind)
		if number > most:
			best.clear()
			most = number
		if number == most:
			best.append(kind)
	return best


func votes_for(kind: String) -> int:
	return votes.values().count(kind)


## The ship whose pilot was the first to come to `kind`; -1 when none voted for it.
func first_for(kind: String) -> int:
	for ship: int in votes:
		if votes[ship] == kind:
			return ship
	return -1


## One of the shafts in `equal` by lot; "" from none.
static func draw(equal: Array[String], run_seed: int, level_index: int) -> String:
	if equal.is_empty():
		return ""
	return equal[RunPlan.fmix32(RunPlan.fmix32(run_seed ^ LOT_SALT) + level_index) % equal.size()]


## Joiner: takes what the host said of the vote (`NetSessionMessages.decode`).
func hear(message: Dictionary) -> void:
	votes = message["votes"]
	seconds_left = message["seconds_left"]


func clear() -> void:
	votes = {}
	seconds_left = -1
	tied = false
	wait.restart()
