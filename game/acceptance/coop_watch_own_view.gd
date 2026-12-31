class_name CoopWatchOwnView
extends RefCounted

## What the pilot's own camera draws while the control room is up (#3256, PRF-4, GFX-3),
## for the m5 `coop_watch` check: whether any of the mine is in it, and what a drawn
## frame of it and of the picture on the screen costs.

## What the pilot may see beside the room: the hands and what is up everywhere.
const BESIDE_THE_ROOM: Array[String] = ["LeftHand", "RightHand", DevMenu.NODE_NAME, VoiceSign.NODE_NAME,
	VoiceTalkersSign.NODE_NAME, RemarkMark.NODE_NAME, UpdateSign.NODE_NAME, CockpitMaterials.LIGHT_NAME]


static func camera_of(main: Node) -> Camera3D:
	return main.get_node("XRRig/Camera") as Camera3D


## What the pilot's camera draws that is neither `room` nor belongs beside it, or "".
static func mine_in_view(main: Node, room: WatchRoom) -> String:
	var mask: int = camera_of(main).cull_mask
	var parts: int = 0
	var pending: Array[Node] = [main]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if (node is Node3D and not (node as Node3D).visible) or BESIDE_THE_ROOM.has(str(node.name)):
			continue
		pending.append_array(node.get_children())
		if not node is VisualInstance3D or ((node as VisualInstance3D).layers & mask) == 0:
			continue
		if not room.is_ancestor_of(node):
			return "the pilot's view of the room has the mine's %s in it" % main.get_path_to(node)
		parts += 1
	return "" if parts > 0 else "the pilot's view does not show the room"


## Writes the draw calls and triangles of the frame just drawn into `measured`, shadows
## with them: the pilot's own view, both eyes in one pass, and the picture.
static func measure(main: Node, picture: WatchPicture, view: String, measured: Dictionary) -> void:
	if not AcceptanceFrameHook.draws_here() or not main.is_inside_tree():
		return
	var views: Dictionary[String, Viewport] = {"own": main.get_viewport(), "picture": picture.viewport}
	for who: String in views:
		var drawn: RID = views[who].get_viewport_rid()
		var draw_calls: int = 0
		var triangles: int = 0
		for pass_type: RenderingServer.ViewportRenderInfoType in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
			draw_calls += RenderingServer.viewport_get_render_info(drawn, pass_type,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			triangles += RenderingServer.viewport_get_render_info(drawn, pass_type,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		measured["%s_draw_calls_%s" % [who, view]] = draw_calls
		measured["%s_triangles_%s" % [who, view]] = triangles
