class_name HubTavernWalker
extends RefCounted

## One tavern miner who walks from group to group (#2789, CRW-2): where he is
## and where he is going. `HubTavernWalkers` moves him. Presentation only (ARC-3).

## The miner's own place, which is also his number in the crowd.
var home: int = 0
## The place he stands at, or walks to; nobody else takes it.
var spot: int = 0
## Where he is in plan and how he is turned, at the last tick and the one before.
var at: Vector2 = Vector2.ZERO
var yaw: float = 0.0
var was_at: Vector2 = Vector2.ZERO
var was_yaw: float = 0.0
var walking: bool = false
## The strides he has walked and how far he is into striding, 0 to 1, at the last
## tick and the one before (`HubTavernGait`).
var phase: float = 0.0
var pace: float = 0.0
var was_phase: float = 0.0
var was_pace: float = 0.0
## Points to walk to in turn, and which is next. Empty while he walks: he lost his way and looks for another.
var way: PackedVector2Array = PackedVector2Array()
var next: int = 0
## The tick he leaves his group at, or looks for a way again.
var due: int = 0
## Ticks he has stood still for someone in his way.
var waited: int = 0
## How many places he has looked at since he last set off, and in all.
var tries: int = 0
var picks: int = 0


## Stands him at `place` of the crowd's places.
func put(place: int, places: Array[Dictionary]) -> void:
	spot = place
	at = Vector2(places[place]["position"].x, places[place]["position"].z)
	yaw = float(places[place]["yaw"])
	was_at = at
	was_yaw = yaw


## Where he is drawn, `share` of the way from the tick before to the last one.
func drawn_at(share: float) -> Vector2:
	return was_at.lerp(at, share)


func drawn_yaw(share: float) -> float:
	return lerp_angle(was_yaw, yaw, share)


## Takes his stride on by the ground he covered in the last tick, one
## stride being `stride` metres of it (0: his legs stay still). One who has stopped
## ends the step he is in, so he stands with his feet together.
func step_on(stride: float, ease_per_tick: float) -> void:
	was_phase = phase
	was_pace = pace
	if stride <= 0.0:
		return
	var gone: float = at.distance_to(was_at)
	if gone > 0.0:
		phase += gone / stride
		pace = move_toward(pace, 1.0, ease_per_tick)
	elif pace > 0.0:
		phase = lerpf(phase, ceilf(phase * 2.0 - 0.001) * 0.5, minf(1.0, ease_per_tick / pace))
		pace = move_toward(pace, 0.0, ease_per_tick)


## His stride as he is drawn at `share`, for his instance (`HubTavernGait.code`).
func drawn_gait(share: float) -> int:
	return HubTavernGait.code(lerpf(was_phase, phase, share), lerpf(was_pace, pace, share))
