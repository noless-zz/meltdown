class_name FlowInput
extends ShipInputSource

## A co-op flow's scripted pilot (#2697): every tick flies `input`, which a
## flow step sets, so one source serves a whole flow.

var input: ShipInput = ShipInput.new()


func next_input(_tick: int) -> ShipInput:
	return input
