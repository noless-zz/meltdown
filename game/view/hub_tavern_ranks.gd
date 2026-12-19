class_name HubTavernRanks
extends RefCounted

## The `ranks` block of `res://view/hub_tavern_crowd.json` (#2593, part of
## #2550; CRW-1, CRW-2, ARC-4, decision record 0017): how a miner's rank shows
## on the chest, beside the role badge, so it reads from the seat.
##
##     "ranks": {"colours": [[r, g, b], ...], "plate": piece, "bars": [piece, ...]}
##
## Both lists go from rank 1 up and are equally long. A miner of rank r wears
## the plate and the first r bars, so the count tells the rank, and every bar
## is in the rank's own colour. The plate is a fixed paint, so the bars stand
## out on any role's uniform. Pieces are in the figure's own format
## (`HubTavernCrowdSpec.piece`) on the `upper` part, so they follow the chest
## when the miner sits.
##
## Any piece painted `HubTavernCrowdSpec.RANK_PAINT` takes the rank's colour and
## is folded away on a miner without a rank; the hall's far stand-in carries one
## (`hall.stand_in`), as bars are too small to count out there. A rank over the
## last one shows as the last, as `CrewRanks` counts it. Presentation only
## (ARC-3, MP-2).

const KEYS: Array[String] = ["colours", "plate", "bars"]
## The figure shader holds this many rank colours.
const MAX_RANKS: int = 6

## Each rank's colour, rank 1 first.
var colours: Array[Color] = []
## Each as `HubTavernCrowdSpec.pieces` holds them; `bars[i]` shows from rank i + 1.
var plate: Dictionary = {}
var bars: Array[Dictionary] = []


## Reads `raw` with `crowd`'s paints already read; returns why it was refused, or "".
func read(raw: Variant, crowd: HubTavernCrowdSpec) -> String:
	var problem: String = HubTavernCrowdSpec._unknown_or_missing(raw, KEYS, "ranks.")
	if problem != "":
		return problem
	var list: Variant = raw["colours"]
	if typeof(list) != TYPE_ARRAY or (list as Array).is_empty() or (list as Array).size() > MAX_RANKS:
		return "\"ranks.colours\" must be a list of 1 to %d colours" % MAX_RANKS
	for i: int in (list as Array).size():
		var colour: Variant = MinerLook.parse_color("ranks.colours[%d]" % i, list[i])
		if colour is String:
			return colour
		colours.append(colour)
	if typeof(raw["bars"]) != TYPE_ARRAY or (raw["bars"] as Array).size() != colours.size():
		return "\"ranks.bars\" must be a list of %d pieces, one for each of ranks.colours" % colours.size()
	var read_plate: Variant = _chest_piece(raw["plate"], "ranks.plate.", crowd)
	if read_plate is String:
		return read_plate
	plate = read_plate
	for i: int in colours.size():
		var bar: Variant = _chest_piece(raw["bars"][i], "ranks.bars[%d]." % i, crowd)
		if bar is String:
			return bar
		if int(bar["paint"]) != HubTavernCrowdSpec.RANK:
			return "\"ranks.bars[%d].paint\" must be \"%s\"" % [i, HubTavernCrowdSpec.RANK_PAINT]
		bars.append(bar)
	return ""


## The rank shown for a miner of `rank`: 0, no rank, shows nothing.
func shown(rank: int) -> int:
	return clampi(rank, 0, colours.size())


## The pieces a miner of `rank` wears, the plate first.
func worn(rank: int) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	if shown(rank) > 0:
		pieces.append(plate)
		pieces.append_array(bars.slice(0, shown(rank)))
	return pieces


static func _chest_piece(raw: Variant, field: String, crowd: HubTavernCrowdSpec) -> Variant:
	var read_piece: Variant = crowd.piece(raw, field)
	if read_piece is Dictionary and int(read_piece["part"]) != HubTavernBadges.PART:
		return "\"%spart\" must be \"%s\": a rank sits on the chest" % [field,
			HubTavernCrowdSpec.PARTS[HubTavernBadges.PART]]
	return read_piece
