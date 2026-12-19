class_name FoveationSwapchain
extends RefCounted

## Has the headset's eye pictures made anew when foveation goes on or off while
## the session runs (#2758, GFX-1, PRF-1).
##
## The runtime gives a density map only to pictures that were made while the
## level was above 0, and Godot 4.7.2 makes them once, at the session's first
## frame (`OpenXRAPI::pre_draw_viewport`). It makes them again only when their
## size changes, or when subsampled images go on or off; with those off, a
## level chosen in the dev menu would never get the headset's map. So the size
## is changed for one frame and put back with the next: twice new pictures,
## the second at the old size.
##
## Both writes happen at `SceneTree.process_frame`, before any node's process:
## the viewport takes its size over in its own internal process, and a write
## after that would draw one frame into pictures of another size.

## The size for the one frame, as a share of the usual one. Small, and enough
## to change a picture of any real size by whole pixels.
const NUDGE: float = 1.01

var _runtime: Object = null
## Sent at the start of each frame; a null signal in tests that call `step` themselves.
var _frame: Signal = Signal()
var _usual: float = 1.0
var _pending: bool = false
var _nudged: bool = false


## Starts it at the next `frame`. Asked again while one is
## under way it does nothing: the pictures still to be made follow the newest level.
func remake(runtime: Object, frame: Signal) -> void:
	if _pending:
		return
	_runtime = runtime
	_frame = frame
	_pending = true
	_wait()


## One frame's start: first the changed size, then the usual one. Public for the tests.
func step() -> void:
	if not _pending:
		return
	if _nudged:
		finish()
		return
	_usual = float(_runtime.get("render_target_size_multiplier"))
	_runtime.set("render_target_size_multiplier", _usual * NUDGE)
	_nudged = true
	_wait()


## Puts the usual size back now, when the session ends in between.
func finish() -> void:
	if _nudged:
		_runtime.set("render_target_size_multiplier", _usual)
	_nudged = false
	_pending = false


func _wait() -> void:
	if not _frame.is_null() and not _frame.is_connected(step):
		_frame.connect(step, CONNECT_ONE_SHOT)
