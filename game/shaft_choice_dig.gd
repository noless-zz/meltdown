class_name ShaftChoiceDig
extends RefCounted

## Plays the carrier's dig before and behind the shaft panel (#1959, `DigScene`,
## RUN-1, CMF-3). Split from `ShaftChoiceWiring`, which tells it when the panel
## opens, passes a frame and closes; it sits beside `main.gd` because it reads
## `RunWiring`.
##
## Between the escape and the shaft choice the carrier drills down to the
## next section: the escape screen's press starts the dig,
## with the depth of the level escaped and of the next one, and the panel
## stays hidden and takes no press until `DigMotion.done` says the dig has
## played its least time (`min_seconds` in `xr/dig_scene.json`). Nothing is
## loading while the dig plays: the confirm closes the panel and the dig and
## the next level is built a frame later, behind a dark frame
## (`LevelChange.CONFIRMED`, #1980). The panel
## then appears in front of the still-digging hangar, and the dig ends when
## the panel closes. On the presets in its `still_presets` the hangar holds
## still and only the rock moves; the camera is never moved (CMF-3, ARC-3).
## It reads the run's depth and writes nothing (MP-2).

## Under the rig once `attach` has run, null before; null plays no dig.
var scene: DigScene = null
## True from `open` until the dig has played its least time: the panel is hidden
## and takes no press. Never set without a dig.
var before_panel: bool = false

## Set by `open`, so the dig starts on the first update.
var _depths: Vector2i = Vector2i.ZERO


func attach(rig: Node3D) -> void:
	scene = DigScene.new()
	rig.add_child(scene)  # Beside the panel, so it shows while the panel is still hidden.


func open(run: RunWiring) -> void:
	_depths = depths(run)
	before_panel = scene != null


## The depth of the level `run` just escaped and of the one the dig goes down
## to, as `Vector2i(from, to)`; 1 to 2 without a run. Called after the escape
## moved the run on, so its current level is already the next one.
static func depths(run: RunWiring) -> Vector2i:
	if run == null or run.state == null:
		return Vector2i(1, 2)
	var next: int = run.state.current_depth()
	return Vector2i(maxi(next - 1, 1), next)


## Starts the dig on the first update after `open`, at the head point and with
## the run's `place` over its readout, then moves it on.
func show(seconds: float, preset: int, place: Vector3i, head_point: Transform3D = Transform3D.IDENTITY) -> void:
	if scene == null:
		return
	if _depths != Vector2i.ZERO:
		scene.start(preset, head_point, _depths.x, _depths.y, place)
		_depths = Vector2i.ZERO
	else:
		scene.advance(seconds)
	scene.show_frame()


## Whether the dig before the panel has just played its least time.
func played() -> bool:
	if scene.motion.done(false):  # The level is built after the dig has closed, behind the dark (#1980).
		before_panel = false
	return not before_panel


## Puts the dig away, while the panel may stay up.
func finish() -> void:
	if scene != null:
		scene.finish()


func close() -> void:
	_depths = Vector2i.ZERO
	before_panel = false
	finish()
