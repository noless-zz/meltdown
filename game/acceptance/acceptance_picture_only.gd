class_name AcceptancePictureOnly
extends RefCounted

## Flies a step without drawing it, except for the last second before each picture (#2590, DEV-8,
## GFX-1). The runner flies one tick per frame. A CI machine has no GPU and takes about a tenth of a
## second to draw one, so a replay of 3,000 ticks ran into the step's time limit before its picture.
##
## Only the launch switch turns this on, for the release's fixed pictures (`tools/draw_release_pictures.sh`).
## Never use it for a step that measures frames: the skipped ones are not in its numbers.
##
## Drawing is all that is skipped: the replay flies every tick and ends on the same hash (ARC-2).
## Checks that draw their own picture (`RenderingServer.force_draw`) do so with the drawing on.

const ARG: String = "--acceptance-pictures-only"
## Ticks drawn before a picture and before the replay's end, so what builds up from frame to frame
## (particles, fades) looks as it does in a flight that was drawn throughout.
const LEAD_TICKS: int = 60

## Called with whether the next frame is drawn; tests pass their own.
var draw: Callable = Callable()


## The live one when the launch switch is set, else null: every frame is then drawn, as always.
static func from_launch(user_args: PackedStringArray) -> AcceptancePictureOnly:
	if not user_args.has(ARG):
		return null
	var live: AcceptancePictureOnly = AcceptancePictureOnly.new()
	live.draw = set_drawing
	return live


## Godot draws a frame with the render loop off too when resources wait to be uploaded or freed,
## which a fight causes on most ticks, so the main view's 3D goes off with it.
static func set_drawing(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.disable_3d = not on


## Whether the frame flown from `tick` is drawn: one that ends within LEAD_TICKS of a picture in
## `picture_ticks` or of the replay's end, where the step's checks take theirs.
static func draws(tick: int, end_tick: int, picture_ticks: Array[int]) -> bool:
	if tick >= end_tick - LEAD_TICKS:
		return true
	for wanted: int in picture_ticks:
		if tick < wanted and tick >= wanted - LEAD_TICKS:
			return true
	return false


## Called with the session's tick before the runner flies it.
func follow(tick: int, end_tick: int, picture_ticks: Array[int]) -> void:
	draw.call(draws(tick, end_tick, picture_ticks))


## The step ended, or timed out part way: what comes next is drawn.
func end() -> void:
	draw.call(true)
