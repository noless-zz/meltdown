class_name AcceptanceFrameEdges
extends RefCounted

## Names the engine's own work at the two ends of a frame's view update (#2654,
## PRF-1, PRF-2). The view update runs from the tree's `process_frame` signal
## to the render server's `frame_pre_draw`, so it also holds what Godot does
## outside every script's `_process`:
## - `engine_before_scripts`: deferred calls left from before the frame and the
##   transform notifications they cause;
## - `engine_after_scripts`: the deferred calls, freed nodes, timers, tweens and
##   transform notifications that follow the last script.
## Two nodes added while a step measures, one processed before every other node
## and one after, mark where the scripts begin and end. Work the engine does
## between two scripts (its own nodes' processing) stays in the report's rest.
## Reads only the clock (ARC-3, MP-2).

const BEFORE: StringName = &"engine_before_scripts"
const AFTER: StringName = &"engine_after_scripts"
const FIRST: int = -RenderScaler.PROCESS_LAST
const LAST: int = RenderScaler.PROCESS_LAST + 1


## One end of the scripts' work.
class Edge:
	extends Node
	var is_first: bool = false
	## Called after the last script, when set (#2720).
	var scripts_done: Callable = Callable()

	func _init(p_is_first: bool) -> void:
		is_first = p_is_first
		process_priority = FIRST if is_first else LAST

	func _process(_delta: float) -> void:
		if is_first:
			ViewPartTimes.lap(BEFORE)
		else:
			ViewPartTimes.begin()
			if scripts_done.is_valid():
				scripts_done.call()


var _nodes: Array[Edge] = []


## Starts marking `tree`'s frames. `scripts_done`, when given, is called after each frame's
## last script; a headless step ends its frame from there (`AcceptanceHeadlessParts`).
func attach(tree: SceneTree, scripts_done: Callable = Callable()) -> void:
	if not _nodes.is_empty():
		return
	tree.process_frame.connect(ViewPartTimes.begin)
	for is_first: bool in [true, false]:
		var edge: Edge = Edge.new(is_first)
		edge.scripts_done = scripts_done
		tree.root.add_child(edge)
		_nodes.append(edge)


## The frame's scripts and the engine's work after them are done.
func drawn() -> void:
	ViewPartTimes.lap(AFTER)


## Stops marking; `tree` is the one `attach` was given, or null when it is gone.
func detach(tree: SceneTree) -> void:
	if tree != null and tree.process_frame.is_connected(ViewPartTimes.begin):
		tree.process_frame.disconnect(ViewPartTimes.begin)
	for edge: Edge in _nodes:
		if is_instance_valid(edge):
			edge.scripts_done = Callable()  # It may still run once before it is freed.
			edge.queue_free()
	_nodes.clear()
