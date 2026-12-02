extends RefCounted

## Finds network objects held by a scene (#1612, PLT-1): the game's own peers
## (`NetHost`, `NetClient`) and Godot's sockets and multiplayer peers. It walks
## every node under the root and the script variables of each, following
## objects, arrays and dictionaries a few references deep, so a peer kept by a
## wiring object on the main scene is found. Test helper, not game code.

## Godot classes that open or hold a connection. `HTTPRequest` is left out:
## the update check is allowed one on the headset, and it is no peer.
const NATIVE_CLASSES: Array[String] = ["ENetConnection", "ENetPacketPeer", "MultiplayerPeer",
	"WebSocketPeer", "PacketPeerUDP", "StreamPeerTCP", "TCPServer", "UDPServer", "HTTPClient",
	"WebRTCPeerConnection"]
## The game's own peers, by script class name.
const SCRIPT_CLASSES: Array[String] = ["NetHost", "NetClient"]
## `OfflineMultiplayerPeer` is what a scene with no network has.
const ALLOWED_CLASSES: Array[String] = ["OfflineMultiplayerPeer"]
## How many references from a node the walk follows.
const MAX_DEPTH: int = 5
## Enough for the main scene with a generated level; stops a runaway walk.
const MAX_OBJECTS: int = 200000


## A line per network object found under `root`, naming where it was held;
## empty when there is none.
static func find(root: Node) -> Array[String]:
	var found: Array[String] = []
	var seen: Dictionary[int, bool] = {}
	var nodes: Array[Node] = [root]
	nodes.append_array(root.find_children("*", "", true, false))
	for node: Node in nodes:
		_walk(node, str(root.get_path_to(node)), 0, seen, found)
	return found


## The class name `object` is flagged by, or "".
static func network_class(object: Object) -> String:
	for allowed: String in ALLOWED_CLASSES:
		if object.is_class(allowed):
			return ""
	for native: String in NATIVE_CLASSES:
		if object.is_class(native):
			return native
	var script: Script = object.get_script() as Script
	while script != null:
		if SCRIPT_CLASSES.has(String(script.get_global_name())):
			return String(script.get_global_name())
		script = script.get_base_script()
	return ""


static func _walk(value: Variant, where: String, depth: int, seen: Dictionary[int, bool],
		found: Array[String]) -> void:
	if depth > MAX_DEPTH or seen.size() >= MAX_OBJECTS:
		return
	if value is Array:
		var index: int = 0
		for item: Variant in value:
			_walk(item, "%s[%d]" % [where, index], depth + 1, seen, found)
			index += 1
		return
	if value is Dictionary:
		for key: Variant in value:
			_walk((value as Dictionary)[key], "%s[%s]" % [where, key], depth + 1, seen, found)
		return
	if not value is Object or not is_instance_valid(value):
		return
	var object: Object = value
	if seen.has(object.get_instance_id()):
		return
	seen[object.get_instance_id()] = true
	var flagged: String = network_class(object)
	if flagged != "":
		found.append("%s holds a %s" % [where, flagged])
		return
	# Nodes are walked from the node list; following one here would only repeat it.
	if object is Node and depth > 0:
		return
	for property: Dictionary in object.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var property_name: String = str(property["name"])
			_walk(object.get(property_name), "%s.%s" % [where, property_name], depth + 1, seen, found)
