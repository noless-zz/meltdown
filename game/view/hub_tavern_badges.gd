class_name HubTavernBadges
extends RefCounted

## The `badges` block of `res://view/hub_tavern_crowd.json` (#2539, part 4 of
## #2519; CRW-1, CRW-2, ARC-4): the chest badge each crew role wears, so a
## miner's job reads from the seat by its shape as well as by the uniform's
## colour.
##
##     "badges": {role id: [piece, ...]}
##
## Each piece is in the figure's own format (`HubTavernCrowdSpec.piece`) and on
## the `upper` part, so it follows the chest when the miner sits. Every figure
## mesh carries every role's badge, each piece marked with its badge's number
## (`number`), and the figure shader folds away the pieces of every badge but
## the miner's own: the crowd stays one mesh, one material and one draw call
## (PRF-4). A role the block does not name wears no badge. Presentation only
## (ARC-3, MP-2).
##
## The miner's badge number and rank (`HubTavernRanks`) reach the shader in its
## instance's custom alpha beside the seat height (`pack`), because the role
## colour fills the other three channels and a seat is never more than a metre high.
## So do the miner's own moment, which keeps him out of step with his neighbours, and
## a walker's stride (`HubTavernGait.code`), below a seat height of 0 (#2790). The
## largest number is below 2048, where the instance's 32-bit float still holds
## every stride exactly and a seat to a tenth of a millimetre.

## A seat height is below half of this, so the two never mix in `pack`.
const STRIDE: float = 2.0
## A badge's number is below this, so badge and rank never mix in `pack` either.
const RANK_STRIDE: int = 8
## A rank is below `RANK_STRIDE` too; above it come this many moments.
const MOMENTS: int = 16
const MOMENT_STRIDE: int = RANK_STRIDE * RANK_STRIDE
## Strides in a metre below the seat: all of `HubTavernGait.CODES` fit in the half metre there is.
const GAIT_STRIDE: int = HubTavernGait.CODES * 2
const MAX_PIECES: int = 4
## The badges' part: the upper body, so a seated miner's badge sits on its chest.
const PART: int = 0

## Role id to its badge's pieces, each as `HubTavernCrowdSpec.pieces` holds them.
var pieces: Dictionary[String, Array] = {}
## The roles with a badge in file order; a badge's number is its place here plus one.
var order: Array[String] = []


## Reads `raw` with `crowd`'s paints and roles already read; returns why it was refused, or "".
func read(raw: Variant, crowd: HubTavernCrowdSpec) -> String:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"badges\" must be an object of role id to a list of pieces"
	if (raw as Dictionary).size() >= RANK_STRIDE:
		return "\"badges\" may name at most %d roles" % (RANK_STRIDE - 1)
	for role: Variant in raw:
		var id: String = str(role)
		if not crowd.roles.has(id):
			return "\"badges.%s\" names no role in \"roles\"" % id
		var list: Variant = raw[role]
		if typeof(list) != TYPE_ARRAY or (list as Array).is_empty() or (list as Array).size() > MAX_PIECES:
			return "\"badges.%s\" must be a list of 1 to %d pieces" % [id, MAX_PIECES]
		var read_pieces: Array[Dictionary] = []
		for i: int in (list as Array).size():
			var field: String = "badges.%s[%d]." % [id, i]
			var read_piece: Variant = crowd.piece(list[i], field)
			if read_piece is String:
				return read_piece
			if int(read_piece["part"]) != PART:
				return "\"%spart\" must be \"%s\": a badge sits on the chest" % [field, HubTavernCrowdSpec.PARTS[PART]]
			read_pieces.append(read_piece)
		pieces[id] = read_pieces
		order.append(id)
	return ""


## The number of `role`'s badge, from 1 in file order, or 0 when it wears none.
func number(role: String) -> int:
	return order.find(role) + 1


## A seat height, a badge number, a rank, a moment below `MOMENTS` and the stride of one
## who walks (and so has no seat) in one float, for the instance's custom alpha.
static func pack(seat: float, badge: int, rank: int = 0, moment: int = 0, gait: int = 0) -> float:
	var height: float = seat if gait == 0 else -float(gait) / float(GAIT_STRIDE)
	return height + STRIDE * float(badge + RANK_STRIDE * rank + MOMENT_STRIDE * moment)


## The badge number `pack` put in `packed`; the shader reads it the same way.
static func badge_of(packed: float) -> int:
	return _marks(packed) % RANK_STRIDE


## The rank `pack` put in `packed`.
static func rank_of(packed: float) -> int:
	@warning_ignore("integer_division")
	return _marks(packed) / RANK_STRIDE % RANK_STRIDE


static func moment_of(packed: float) -> int:
	@warning_ignore("integer_division")
	return _marks(packed) / MOMENT_STRIDE


## The stride `pack` put in `packed`, 0 for one who does not walk.
static func gait_of(packed: float) -> int:
	return maxi(0, roundi((STRIDE * float(_marks(packed)) - packed) * float(GAIT_STRIDE)))


## The seat height `pack` put in `packed`.
static func seat_of(packed: float) -> float:
	return maxf(0.0, packed - STRIDE * float(_marks(packed)))


static func _marks(packed: float) -> int:
	return floori(packed / STRIDE + 0.25)
