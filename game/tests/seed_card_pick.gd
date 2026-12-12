extends SceneTree

## The seed pick of `seed_card.gd` (#532, #547, G3): which seeds cover a loop, a
## door, a fire and the longest escape, flown by the bot under `--fair`, and the
## pick line. It is `seed_card.gd`'s base script, so it extends `SceneTree`, and it
## lives apart so that file stays under the 300-line limit (issue #2129); callers
## keep reaching every name through `seed_card.gd`.

const M3SeedPick := preload("res://tests/m3_seed_pick.gd")
const PICK_TAG: String = "MELTDOWN_SEED_PICK"
## What a pick must cover between its seeds, in the order the pick line lists them.
const KINDS: Array[String] = ["loop", "door", "fire", "longest"]


## The kinds of `KINDS` that `seed_card` has; "longest" when its escape is
## `longest_mm`.
static func kinds_of(seed_card: Dictionary, longest_mm: int) -> Array[String]:
	var found: Array[String] = []
	if seed_card["loops"] > 0:
		found.append("loop")
	if seed_card["doors"] > 0:
		found.append("door")
	if seed_card["fires"] > 0:
		found.append("fire")
	if seed_card["escape_mm"] == longest_mm and longest_mm > 0:
		found.append("longest")
	return found


## `count` seeds from the valid `seed_cards` that cover `KINDS` between them, as
## {"seeds": [...], "missing": [kinds the chosen seeds do not cover]}. The
## longest escape is the longest among the valid cards. Seeds in `avoid` (the
## suite's, which the owner has watched the bot fly) are left out unless the
## other seeds cannot cover all four kinds. Each pass is greedy: the seed
## covering most of what is still missing, on a tie a seed outside `avoid`, then
## the lowest seed. It depends only on the cards, so a range always gives the
## same pick.
##
## With `fair`, a seed is only taken once `flyer` (a callable from a seed to
## {"escaped": bool, "tick": int}, `bot_flight` when none is given) says the bot
## escaped it; a lost seed is skipped and the next best is tried. Only seeds the
## greedy pass is about to take are flown, each at most once. "longest" then
## means the longest escape the bot gets out of, found by flying the valid
## seeds longest first until one escapes: the range's longest may be an ambush,
## and the pick could never cover it. The result gains "fair": true and
## "escape_ticks" ({seed: tick} for the chosen seeds). Without `fair` the
## flyer is never called.
static func pick(seed_cards: Array[Dictionary], avoid: Array[int], count: int = 3,
		fair: bool = false, flyer: Callable = Callable()) -> Dictionary:
	var valid: Array[Dictionary] = []
	var longest_mm: int = 0
	for seed_card: Dictionary in seed_cards:
		if seed_card.get("valid", false):
			valid.append(seed_card)
			longest_mm = maxi(longest_mm, seed_card["escape_mm"])
	# seed -> the flyer's answer; shared by both passes so no seed flies twice.
	var flights: Dictionary = {}
	if fair:
		if not flyer.is_valid():
			flyer = bot_flight
		longest_mm = _fair_longest(valid, flyer, flights)
	var unseen: Dictionary = _greedy(valid, longest_mm, avoid, true, count, fair, flyer, flights)
	var picked: Dictionary = unseen
	if not (unseen["missing"] as Array).is_empty():
		var any: Dictionary = _greedy(valid, longest_mm, avoid, false, count, fair, flyer, flights)
		if (any["missing"] as Array).size() < (unseen["missing"] as Array).size():
			picked = any
	if fair:
		var ticks: Dictionary = {}
		for level_seed: int in picked["seeds"]:
			ticks[level_seed] = int(flights[level_seed]["tick"])
		picked["fair"] = true
		picked["escape_ticks"] = ticks
	return picked


## The bot pilot's flight on `level_seed` as the m3 seed step flies it
## (`M3SeedPick.fly`, used read only): {"escaped": bool, "tick": int}, the tick
## the run ended on. An escape means the reactor was destroyed first (`ExitRule`).
static func bot_flight(level_seed: int) -> Dictionary:
	var flown: M3SeedPick.Flown = M3SeedPick.fly(level_seed)
	var tick: int = flown.session.sim.tick if flown.session != null else 0
	return {"escaped": flown.escaped, "tick": tick}


static func _escapes(level_seed: int, flyer: Callable, flights: Dictionary) -> bool:
	if not flights.has(level_seed):
		var answer: Variant = flyer.call(level_seed)
		flights[level_seed] = answer if answer is Dictionary else {"escaped": false, "tick": 0}
	return bool(flights[level_seed].get("escaped", false))


## The longest escape among the valid seeds the bot gets out of, or 0.
static func _fair_longest(valid: Array[Dictionary], flyer: Callable, flights: Dictionary) -> int:
	var order: Array[Dictionary] = valid.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["escape_mm"] > b["escape_mm"] \
				or (a["escape_mm"] == b["escape_mm"] and a["seed"] < b["seed"]))
	for seed_card: Dictionary in order:
		if seed_card["escape_mm"] <= 0:
			break
		if _escapes(seed_card["seed"], flyer, flights):
			return seed_card["escape_mm"]
	return 0


static func _greedy(valid: Array[Dictionary], longest_mm: int, avoid: Array[int],
		skip_avoided: bool, count: int, fair: bool = false, flyer: Callable = Callable(),
		flights: Dictionary = {}) -> Dictionary:
	var missing: Array[String] = KINDS.duplicate()
	var chosen: Array[int] = []
	while chosen.size() < count:
		var best: Dictionary = {}
		var best_score: int = -1
		for seed_card: Dictionary in valid:
			var level_seed: int = seed_card["seed"]
			var avoided: bool = avoid.has(level_seed)
			if chosen.has(level_seed) or (avoided and skip_avoided):
				continue
			if fair and flights.has(level_seed) and not flights[level_seed].get("escaped", false):
				continue
			var covered: int = 0
			for kind: String in kinds_of(seed_card, longest_mm):
				if missing.has(kind):
					covered += 1
			# Coverage first, then an unseen seed, then the lowest seed.
			var score: int = covered * 2 + (0 if avoided else 1)
			if score > best_score or (score == best_score and level_seed < int(best["seed"])):
				best = seed_card
				best_score = score
		if best.is_empty():
			break
		# A lost seed is now in `flights` and skipped, so the loop tries the next best.
		if fair and not _escapes(int(best["seed"]), flyer, flights):
			continue
		chosen.append(int(best["seed"]))
		for kind: String in kinds_of(best, longest_mm):
			missing.erase(kind)
	return {"seeds": chosen, "missing": missing}


## `MELTDOWN_SEED_PICK {"seeds":[a,b,c],"missing":[]}`.
static func pick_line(picked: Dictionary) -> String:
	var seeds: Array[String] = []
	for level_seed: int in picked["seeds"]:
		seeds.append(str(level_seed))
	var missing: Array[String] = []
	for kind: String in picked["missing"]:
		missing.append('"%s"' % kind)
	var fair: String = ',"fair":true' if picked.get("fair", false) else ""
	return '%s {"seeds":[%s],"missing":[%s]%s}' % [PICK_TAG, ",".join(seeds), ",".join(missing),
			fair]
