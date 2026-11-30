class_name AcceptanceLightsSampler
extends RefCounted

## What the `lights_in_view` check samples while its step flies (#1525, GFX-4,
## PRF-2, PRF-8, DEV-6). GFX-4 allows at most 8 dynamic lights in view and
## shadows from the player's headlight only. The hub room and the bolt lights
## each have their own test; this counts the whole scene, where bolts, the
## stress scene's lamps, the reactor and the cockpit all add up.
##
## After every flown tick it searches the scene from the root and counts the
## shown `OmniLight3D` and `SpotLight3D` nodes with energy above zero whose
## range reaches the active camera's frustum, as a sphere of the light's range
## against the frustum's planes. A light in another world (a panel's own
## viewport) is not in this view. Every shown light with energy that casts
## shadows is listed, in view or not, since its shadows can fall into view.
##
## On the headset the step loops its replay (`loop_replay`) until `seconds` of
## drawn frames have been sampled, so 90 Hz and 120 Hz both see the same time.
## Elsewhere frame times mean nothing, so it samples every tick of one pass of
## the replay. It only reads the scene; the simulation's hashes stand (MP-2).

const CHECK: String = "lights_in_view"
const DATA_FILE: String = "res://acceptance/checks/lights_in_view.json"
const DATA_KEYS: Array[String] = ["max_dynamic_lights", "shadow_classes", "seconds"]
## Optional: the open issue that will bring the count under the limit, named
## in the failure while it is open (#1592), so a report says where the fix is.
const KEY_CAP_ISSUE: String = "cap_issue"

## The limit (GFX-4), the script classes allowed to cast shadows, and the
## seconds of drawn frames sampled on the headset; from DATA_FILE (ARC-4).
var max_lights: int = 8
var shadow_classes: Array[String] = ["Headlight"]
var seconds: float = 60.0
var cap_issue: int = 0
var loops: bool = false
## Why the file or the scene could not be sampled, or "".
var problem: String = ""
## Lights in view on each sampled frame, in order.
var counts: PackedInt32Array = PackedInt32Array()
## The first frame with the most lights: its sample index and {group: count}.
var worst_index: int = -1
var worst_groups: Dictionary = {}
## "path (class)" for each light that cast shadows on some frame, first seen
## first, and those of them not of `shadow_classes`.
var shadow_lights: Array[String] = []
var bad_shadow_lights: Array[String] = []
var _seen_seconds: float = 0.0


## The sampler for `step`, or null when it does not list the check.
static func for_step(step: AcceptanceStep, on_headset: bool) -> AcceptanceLightsSampler:
	if not step.has_check(CHECK):
		return null
	var sampler: AcceptanceLightsSampler = AcceptanceLightsSampler.new()
	sampler.loops = on_headset
	sampler.problem = sampler.read_data(FileAccess.get_file_as_string(DATA_FILE)
		if FileAccess.file_exists(DATA_FILE) else "")
	return sampler


## Reads the data file's text into the fields. Returns the problem, or "".
func read_data(text: String) -> String:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return "%s: not a JSON object" % DATA_FILE
	var data: Dictionary = json.data
	for key: Variant in data:
		if not DATA_KEYS.has(key) and key != KEY_CAP_ISSUE:
			return "%s: unknown key %s" % [DATA_FILE, key]
	for key: String in DATA_KEYS:
		if not data.has(key):
			return "%s: needs %s" % [DATA_FILE, key]
	var most: Variant = data["max_dynamic_lights"]
	if not (most is float or most is int) or float(most) != floorf(float(most)) or int(most) < 1:
		return "%s: max_dynamic_lights must be a whole number from 1" % DATA_FILE
	var length: Variant = data["seconds"]
	if not (length is float or length is int) or not float(length) > 0.0 or float(length) > 600.0:
		return "%s: seconds must be above 0 and at most 600" % DATA_FILE
	if not data["shadow_classes"] is Array:
		return "%s: shadow_classes must be a list of class names" % DATA_FILE
	var classes: Array[String] = []
	for name: Variant in data["shadow_classes"]:
		if not name is String or (name as String).is_empty():
			return "%s: shadow_classes must be a list of class names" % DATA_FILE
		classes.append(name)
	var cap: Variant = data.get(KEY_CAP_ISSUE, 0)
	if not (cap is float or cap is int) or float(cap) != floorf(float(cap)) or int(cap) < 0:
		return "%s: cap_issue must be an issue number" % DATA_FILE
	cap_issue = int(cap)
	max_lights = int(most)
	seconds = float(length)
	shadow_classes = classes
	return ""


## One drawn frame of the running step.
func add_frame(frame_seconds: float) -> void:
	_seen_seconds += frame_seconds


## True once the headset has sampled `seconds`; elsewhere the replay flies once.
func done() -> bool:
	return not loops or _seen_seconds >= seconds


## Samples the scene after a flown tick, through its active camera.
func sample_main(main: Node) -> void:
	if problem != "" or (loops and done()):
		return
	var camera: Camera3D = main.get_viewport().get_camera_3d() if main.is_inside_tree() else null
	if camera == null:
		problem = "the scene has no active camera"
		return
	add_sample(count_lights(main.get_tree().root, camera.get_frustum(), shadow_classes))


## Adds one frame's `count_lights` result.
func add_sample(found: Dictionary) -> void:
	var count: int = int(found["count"])
	if worst_index < 0 or count > counts[worst_index]:
		worst_index = counts.size()
		worst_groups = found["groups"]
	counts.append(count)
	for key: String in ["shadows", "bad_shadows"]:
		var seen: Array[String] = shadow_lights if key == "shadows" else bad_shadow_lights
		for line: String in found[key]:
			if not seen.has(line):
				seen.append(line)


## The most lights in view on one frame, or 0 before any sample.
func most() -> int:
	return counts[worst_index] if worst_index >= 0 else 0


## The count that 95% of sampled frames stay at or under.
func p95() -> int:
	if counts.is_empty():
		return 0
	var sorted: Array[int] = []
	for count: int in counts:
		sorted.append(count)
	sorted.sort()
	return sorted[maxi(0, ceili(sorted.size() * 0.95) - 1)]


## The lights under `root` in view of the frustum `planes` (outward normals, as
## `Camera3D.get_frustum` gives them): {"count", "groups": {group: count},
## "shadows": ["path (class)" for each light casting shadows], "bad_shadows":
## those not of `allowed` classes}. A light under a viewport with its own world
## (a panel) is not in this view.
static func count_lights(root: Node, planes: Array[Plane], allowed: Array[String]) -> Dictionary:
	var groups: Dictionary = {}
	var shadows: Array[String] = []
	var bad_shadows: Array[String] = []
	var count: int = 0
	# The engine's own search: a walk in script cost about a millisecond a tick.
	for node: Node in root.find_children("*", "Light3D", true, false):
		if not (node is OmniLight3D or node is SpotLight3D):
			continue
		var light: Light3D = node as Light3D
		if not light.light_energy > 0.0 or not shown_in_view_world(light, root):
			continue
		var kind: String = class_of(light)
		if light.shadow_enabled:
			shadows.append("%s (%s)" % [root.get_path_to(light), kind])
			if not allowed.has(kind):
				bad_shadows.append(shadows.back())
		if not reaches(global_position(light), light_range(light), planes):
			continue
		count += 1
		var group: String = group_of(light)
		groups[group] = int(groups.get(group, 0)) + 1
	return {"count": count, "groups": groups, "shadows": shadows, "bad_shadows": bad_shadows}


## True when a sphere at `center` of `radius` is not wholly outside any plane.
static func reaches(center: Vector3, radius: float, planes: Array[Plane]) -> bool:
	for plane: Plane in planes:
		if plane.distance_to(center) > radius:
			return false
	return true


## False when `light` or a parent up to `root` is hidden, or a viewport on the
## way has its own world. Walked up rather than down: a scene holds far fewer
## lights than nodes.
static func shown_in_view_world(light: Light3D, root: Node) -> bool:
	var node: Node = light
	while node != null and node != root:
		if node is Node3D and not (node as Node3D).visible:
			return false
		if node is Viewport and (node as Viewport).own_world_3d:
			return false
		node = node.get_parent()
	return true


## Where `node` is, from its parents' transforms when it is not in a scene tree.
static func global_position(node: Node3D) -> Vector3:
	if node.is_inside_tree():
		return node.global_position
	var at: Transform3D = node.transform
	var parent: Node = node.get_parent()
	while parent is Node3D:
		at = (parent as Node3D).transform * at
		parent = parent.get_parent()
	return at.origin


static func light_range(light: Light3D) -> float:
	if light is OmniLight3D:
		return (light as OmniLight3D).omni_range
	return (light as SpotLight3D).spot_range


## The light's own script class, or its engine class.
static func class_of(node: Node) -> String:
	var script: Script = node.get_script() as Script
	if script != null and script.get_global_name() != &"":
		return str(script.get_global_name())
	return node.get_class()


## What made the light, for the worst frame's report: the nearest script class
## from the light up (a `Headlight`, a `SceneLights`, a `ReactorView`), or the
## parent's name with its digits dropped when nothing on the way has one.
static func group_of(light: Node) -> String:
	var node: Node = light
	while node != null:
		var script: Script = node.get_script() as Script
		if script != null and script.get_global_name() != &"":
			return str(script.get_global_name())
		node = node.get_parent()
	var parent: Node = light.get_parent()
	var name: String = str(parent.name) if parent != null else str(light.name)
	return name.rstrip("0123456789_ ") if name.rstrip("0123456789_ ") != "" else name

