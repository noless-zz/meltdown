extends RefCounted

## What is no correction puts the own ship right at once, however near (#3381, MP-8,
## COOP-3): a repair after a tow, and a rejoin. A loss that was only guessed glides.

const AHEAD_TICKS: int = 4
const NEAR_M: float = 5.0
## Within the glide, and further than what glided before #3381.
const FAR_M: float = 18.0


## A ship flown a few ticks ahead, destroyed in the agreed game when `lost`, and else
## only in the guess; then the host has it alive `metres` away. Where it is drawn then,
## less its place.
static func _drawn_off(metres: float, lost: bool) -> Vector3:
	var agreed: Sim = Sim.new(1, 1)
	var hull: float = agreed.ships[0].hull
	var prediction: ClientPrediction = ClientPrediction.new(agreed)
	prediction.own_ship = 0
	var shift: OwnShipShift = OwnShipShift.new(prediction)
	for tick: int in AHEAD_TICKS:
		prediction.apply_own(ShipInput.new())
	if lost:
		agreed.ships[0].hull = 0.0
		_agree(agreed, prediction)
	else:
		prediction.predicted.ships[0].hull = 0.0
	_draw(prediction, shift)
	agreed.ships[0].hull = hull
	agreed.ships[0].position += Vector3(metres, 0.0, 0.0)
	_agree(agreed, prediction)
	return _draw(prediction, shift)


static func _agree(agreed: Sim, prediction: ClientPrediction) -> void:
	var inputs: Array[ShipInput] = [ShipInput.new()]
	agreed.step(inputs)
	prediction.on_agreed(agreed, inputs)


static func _draw(prediction: ClientPrediction, shift: OwnShipShift) -> Vector3:
	var ship: ShipState = ShipState.new()
	ship.position = prediction.predicted.ships[0].position
	shift.draw(ship, null)
	return ship.position - prediction.predicted.ships[0].position


func test_a_repaired_ship_is_drawn_in_its_place_at_once() -> String:
	for metres: float in [NEAR_M, FAR_M]:
		var off: Vector3 = _drawn_off(metres, true)
		if off != Vector3.ZERO:
			return "repaired %.0f m from the wreck, the ship is drawn %s off its place" % [metres, off]
	return ""


func test_a_ship_only_guessed_lost_glides() -> String:
	for metres: float in [NEAR_M, FAR_M]:
		var off: float = _drawn_off(metres, false).length()
		if off < metres - 0.2:
			return "moved %.0f m by a wrong guess, the ship is drawn only %.1f m off" % [metres, off]
	return ""


## A tow moves the pod and not the ship, which stays where it was lost until the repair;
## a pilot who rejoins starts where the host's state has the ship.
func test_a_rejoin_starts_in_its_place() -> String:
	var agreed: Sim = Sim.new(1, 1)
	var prediction: ClientPrediction = ClientPrediction.new(agreed)
	agreed.ships[0].position += Vector3(FAR_M, 0.0, 0.0)
	prediction.restart(agreed, 0)
	var off: Vector3 = _draw(prediction, OwnShipShift.new(prediction))
	return "" if off == Vector3.ZERO else "drawn %s off" % off
