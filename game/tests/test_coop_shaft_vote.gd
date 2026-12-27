extends RefCounted

## The team's vote for its next shaft without a network (#3151, decision record
## 0024, RUN-1, MP-1, ARC-2): who is waited for, who wins, and the lot between
## equal votes.

const OFFER: Array[String] = ["chute", "flooded", "deep"]
const RUN_SEED: int = 3151
const WAIT: int = 10000


## `votes` in ship order, "" for none.
static func _cast(votes: Array[String]) -> CoopShaftVote:
	var vote: CoopShaftVote = CoopShaftVote.new()
	for ship: int in votes.size():
		if votes[ship] != "":
			vote.cast(ship, votes[ship])
	return vote


static func _count(vote: CoopShaftVote, pilots: Array[int], now_msec: int) -> String:
	return vote.count(pilots, now_msec, OFFER, RUN_SEED, 1)


func test_most_votes_win_once_all_have_voted() -> String:
	var vote: CoopShaftVote = _cast(["deep", "flooded"])
	if _count(vote, [0, 1, 2], 0) != "" or vote.seconds_left != 10:
		return "two of three votes chose, or %d s are left" % vote.seconds_left
	vote.cast(2, "flooded")
	var kind: String = _count(vote, [0, 1, 2], 20)
	if kind != "flooded" or vote.tied or vote.first_for(kind) != 1 or vote.votes_for(kind) != 2:
		return "three votes chose \"%s\" (tied %s)" % [kind, vote.tied]
	return ""


func test_the_votes_in_count_when_the_time_runs_out() -> String:
	var vote: CoopShaftVote = _cast(["", "deep"])
	if _count(vote, [0, 1, 2], 500) != "" or _count(vote, [0, 1, 2], 500 + WAIT - 1) != "" or vote.seconds_left != 1:
		return "one vote chose before the time, or %d s are left" % vote.seconds_left
	var kind: String = _count(vote, [0, 1, 2], 500 + WAIT)
	return "" if kind == "deep" and not vote.tied else "the time ran out on \"%s\"" % kind


func test_no_vote_chooses_nothing_however_long() -> String:
	var vote: CoopShaftVote = CoopShaftVote.new()
	for now: int in [0, WAIT, WAIT * 5]:
		if _count(vote, [0, 1], now) != "" or vote.seconds_left != -1:
			return "a shaft was chosen without a vote at %d ms" % now
	return ""


func test_a_changed_vote_counts_once_and_does_not_give_more_time() -> String:
	var vote: CoopShaftVote = _cast(["deep"])
	_count(vote, [0, 1], 0)
	vote.cast(0, "chute")
	if _count(vote, [0, 1], WAIT - 1) != "" or vote.votes != ({0: "chute"} as Dictionary[int, String]):
		return "the votes are %s" % vote.votes
	return "" if _count(vote, [0, 1], WAIT) == "chute" else "the time started again with the change"


func test_a_pilot_alone_goes_at_once() -> String:
	return "" if _count(_cast(["flooded"]), [0], 77) == "flooded" else "a pilot alone was made to wait"


func test_a_pilot_who_drops_is_not_waited_for_and_has_no_vote() -> String:
	var before: CoopShaftVote = _cast(["deep"])
	if _count(before, [0, 1], 0) != "" or _count(before, [0], 100) != "deep":
		return "the team waits for a pilot who dropped before voting"
	var after: CoopShaftVote = _cast(["", "flooded", "flooded"])
	_count(after, [0, 1, 2], 0)
	_count(after, [0, 2], 100)
	if after.votes.has(1):
		return "a pilot who dropped still has a vote"
	after.cast(0, "deep")
	_count(after, [0, 1, 2], 200)  # Pilot 1 is back.
	after.cast(1, "deep")
	var kind: String = _count(after, [0, 1, 2], 300)
	return "" if kind == "deep" else "with the pilot back the team flies \"%s\"" % kind


func test_a_vote_whose_only_voter_dropped_waits_for_the_next() -> String:
	var vote: CoopShaftVote = _cast(["", "deep"])
	_count(vote, [0, 1, 2], 0)
	if _count(vote, [0, 2], WAIT * 2) != "" or vote.seconds_left != -1:
		return "a vote that has gone still chose"
	vote.cast(2, "chute")
	return "" if _count(vote, [0, 2], WAIT * 2) == "" and vote.seconds_left == 10 else "the next voter got no time of their own"


func test_a_tie_of_two_and_of_three_is_drawn_between_the_equal_ones() -> String:
	var two: CoopShaftVote = _cast(["deep", "chute", "deep", "chute"])
	var kind: String = _count(two, [0, 1, 2, 3], 0)
	if not two.tied or not ["deep", "chute"].has(kind) or two.leaders(OFFER) != (["chute", "deep"] as Array[String]):
		return "two against two gave \"%s\" (tied %s)" % [kind, two.tied]
	var three: CoopShaftVote = _cast(["deep", "chute", "flooded"])
	kind = _count(three, [0, 1, 2], 0)
	if not three.tied or not OFFER.has(kind) or three.leaders(OFFER) != OFFER:
		return "one vote each gave \"%s\" (tied %s)" % [kind, three.tied]
	return ""


## The order in which the votes came changes nothing.
func test_the_lot_is_the_same_every_time_and_falls_on_every_shaft() -> String:
	for equal: Array[String] in [["chute", "deep"] as Array[String], OFFER]:
		var drawn: Dictionary[String, int] = {}
		var pilots: Array[int] = []
		pilots.assign(range(equal.size()))
		for run_seed: int in 100:
			var first: String = ""
			for turn: int in 2:
				var vote: CoopShaftVote = CoopShaftVote.new()
				for ship: int in equal.size():
					vote.cast(ship, equal[ship if turn == 0 else equal.size() - 1 - ship])
				var kind: String = vote.count(pilots, 0, OFFER, run_seed, 1)
				if turn == 1 and kind != first:
					return "seed %d drew %s, then %s" % [run_seed, first, kind]
				first = kind
			drawn[first] = drawn.get(first, 0) + 1
		for kind: String in equal:
			if drawn.get(kind, 0) < 100 / equal.size() / 2:
				return "100 runs drew %s" % drawn
	var levels: Dictionary[String, bool] = {}
	for level_index: int in 20:
		levels[CoopShaftVote.draw(OFFER, RUN_SEED, level_index)] = true
	return "" if levels.size() == OFFER.size() else "a run draws only %s on its levels" % [levels.keys()]
