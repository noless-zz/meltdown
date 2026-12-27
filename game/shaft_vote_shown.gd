class_name ShaftVoteShown
extends RefCounted

## Hands a co-op team's vote for the next shaft to the shaft panel's model
## (#3155, decision record 0024, RUN-1, MP-1, MP-2): who voted for what, the
## seconds left, and once it is over how the shaft was taken. Split from
## `ShaftChoiceWiring`; it sits beside `main.gd` because it reads `CoopRun`, and
## writes nothing to it.
##
## With one pilot left in the game there is no vote to show: their press flies
## on, and the panel closes at once, as in a solo run.


## Whether nobody else is in the game to vote. Only the host can be left alone:
## a joiner without the host has no game.
static func alone(team: CoopRun) -> bool:
	return team.is_host and team.pilots.size() < 2


## Puts the vote as it stands on `model`, worded with the panel's `picks` block.
static func follow(model: ShaftPanelModel, team: CoopRun, picks: Dictionary) -> void:
	var by_ship: Dictionary[int, String] = {}
	model.own_ship = team.own_ship
	model.seconds_left = -1
	if not alone(team):
		by_ship = team.vote.votes.duplicate()
		if not team.vote.votes.is_empty():  # A joiner's own vote starts no time before the host says so.
			model.seconds_left = team.vote.seconds_left
		if team.requested != "" and team.own_ship >= 0:  # At once, before the host has counted it.
			by_ship[team.own_ship] = team.requested
	model.votes = by_ship
	model.put_note(team.requested, picks["own_text"])


## Marks the shaft `team` took and says how. False, changing nothing, when there
## was nobody to vote with, how is not known, or the look gives it no time.
static func settle(model: ShaftPanelModel, team: CoopRun, picks: Dictionary) -> bool:
	var said: String = ShaftPanelPicks.taken_text(picks, team.vote.votes_for(team.chose), team.vote.tied)
	if alone(team) or said == "" or not model.kinds.has(team.chose) or float(picks["taken_seconds"]) <= 0.0:
		return false
	model.highlight = model.kinds.find(team.chose)
	model.votes = team.vote.votes
	model.own_ship = team.own_ship
	model.seconds_left = -1
	model.put_note(team.chose, said)
	model.settled = true
	return true
