class_name CoopShaftChoice
extends RefCounted

## The shaft choice in co-op (#2298, RUN-1, MP-1, decision record 0016 choice
## 5): every peer holds the same `RunState`, built from the same run seed and
## shaft file, so every peer computes the same offer. Only the host applies a
## choice: a joiner's pick is sent to the host (decision record 0019, #2700,
## `CoopRun.take_pick`), which takes the first valid one. The choice travels as
## one SHAFT message, and a client takes the shaft only from that message, so
## a client's own panel never changes its run and the whole team flies the
## level the host took.

var state: RunState = null
var is_host: bool = false
## Why the most recent pick or message was not taken; empty after one that was.
var refusal: String = ""


func _init(p_state: RunState, p_is_host: bool) -> void:
	state = p_state
	is_host = p_is_host


## The shafts on offer now, the same on every peer; empty when no choice is due.
func offer() -> Array[String]:
	return state.offer()


## A pick from this headset's own shaft panel. On the host it takes the shaft
## and returns the SHAFT message for every client; on a client it changes
## nothing and returns an empty message: the host applies every choice.
func pick(kind: String) -> PackedByteArray:
	if not is_host:
		refusal = "the host chooses the shaft"
		return PackedByteArray()
	if not state.choose(kind):
		refusal = "shaft \"%s\" is not on offer" % kind
		return PackedByteArray()
	refusal = ""
	return CoopLobbyMessages.encode_shaft(state.level_index, kind)


## Client: takes the host's choice from a SHAFT message. Returns "" or the
## problem: a message that is not a shaft choice, for another level, or a
## shaft this run does not offer (the peers would then disagree).
func apply(bytes: PackedByteArray) -> String:
	var message: Dictionary = CoopLobbyMessages.decode(bytes)
	if message.has("error"):
		return message["error"]
	if int(message["type"]) != CoopLobbyMessages.SHAFT:
		return "a lobby message of type %d is no shaft choice" % message["type"]
	if is_host:
		return "the host takes no shaft choice from a client"
	if int(message["level_index"]) != state.level_index or not state.needs_choice():
		return "the host chose for level %d, but this run is at level %d%s" % [
			message["level_index"], state.level_index, "" if state.needs_choice() else " with no choice due"]
	if not state.choose(message["kind"]):
		return "the host chose shaft \"%s\", which this run does not offer: %s" % [message["kind"], state.offer()]
	return ""
