class_name WatchPictureMask
extends RefCounted

## Keeps things out of the picture of a watched teammate (#3196, MP-10) that the
## pilot's own eye goes on drawing: what hangs on the pilot's own rig, the marks
## of their own flying, and the watched ship in the view from its seat.
##
## Hiding them would not do: a hidden node is gone from both views, and the
## marks set `visible` themselves every frame. Instead a kept-out node changes
## the default render layer for `OUT_LAYER_BIT`. The pilot's camera draws both
## in flight and neither in the control room (`WatchOwnView`); the picture's
## camera leaves this one out (`PICTURE_MASK`). Lights are drawn by layer too, so the pilot's own headlight
## does not light the picture.

const DEFAULT_LAYER_BIT: int = 1
## Render layer 17, unused by anything else in the game.
const OUT_LAYER_BIT: int = 1 << 16
const ALL_LAYERS: int = 0xFFFFF
## What the picture's camera draws: all but this layer, the home base and the hands.
const PICTURE_MASK: int = ALL_LAYERS & ~(OUT_LAYER_BIT | HubRoom.LAYER_BIT | HubRoom.HANDS_LAYER_BIT)
## How many nodes `hold` looks at in one call.
const HELD_AT_ONCE: int = 32

## Lights under the roots go out of the picture too, or stay in it.
var takes_lights: bool = true

var _roots: Array[Node] = []
var _nodes: Array[VisualInstance3D] = []
var _next: int = 0


func _init(p_takes_lights: bool = true) -> void:
	takes_lights = p_takes_lights


## Takes `root` and everything under it out of the picture.
func take(root: Node) -> void:
	_roots.append(root)
	_take_under(root)


## `SceneTree.node_added`: what is hung under a root later goes out as well.
func take_added(node: Node) -> void:
	if not node is VisualInstance3D:
		return
	for root: Node in _roots:
		if is_instance_valid(root) and (root == node or root.is_ancestor_of(node)):
			_take_one(node as VisualInstance3D)
			return


## Takes out again whatever set its own layers since, as a console row or the
## menu's cover does; called for each picture. The rig is some 500 nodes, so a
## call looks at the next `HELD_AT_ONCE` only and comes round within a fraction
## of a second (PRF-2).
func hold() -> void:
	for step: int in mini(HELD_AT_ONCE, _nodes.size()):
		_next = (_next + 1) % _nodes.size()
		var node: Variant = _nodes[_next]
		if is_instance_valid(node):
			_put_out(node as VisualInstance3D)


## Gives every node its own layer back.
func release() -> void:
	for node: Variant in _nodes:
		if is_instance_valid(node) and ((node as VisualInstance3D).layers & OUT_LAYER_BIT) != 0:
			(node as VisualInstance3D).layers = (node as VisualInstance3D).layers & ~OUT_LAYER_BIT | DEFAULT_LAYER_BIT
	_nodes.clear()
	_roots.clear()


func count() -> int:
	return _nodes.size()


func _take_under(node: Node) -> void:
	if node is VisualInstance3D:
		_take_one(node as VisualInstance3D)
	for child: Node in node.get_children():
		_take_under(child)


func _take_one(node: VisualInstance3D) -> void:
	if (node is Light3D and not takes_lights) or _nodes.has(node):
		return
	_nodes.append(node)
	_put_out(node)


static func _put_out(node: VisualInstance3D) -> void:
	if (node.layers & DEFAULT_LAYER_BIT) != 0:
		node.layers = node.layers & ~DEFAULT_LAYER_BIT | OUT_LAYER_BIT
