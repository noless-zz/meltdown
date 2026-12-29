class_name PictureWordsStood
extends RefCounted

## Whether the words in a step's pictures stood in the scene a frame before each was
## taken (#3232, DEV-6): a `Label3D` builds its letters as the frame ends, so one made,
## changed or shown in the picture's own frame is drawn blank. Headless nothing is
## drawn, but the pictures are asked for, so this stands in for the renderer.

var _runner: AcceptanceRunner = null
## The text of every label in sight as the last frame ended, by its instance id.
var _stood: Dictionary[int, String] = {}
var _pictures: int = 0
var _problem: String = ""


func _init(runner: AcceptanceRunner) -> void:
	_runner = runner
	runner.screenshots.grab = _grab


## Call after each of the runner's frames.
func frame_ended() -> void:
	var hook: AcceptanceFrameHook = _runner.frame_hook()
	if hook != null and hook.waiting():
		_stood = _in_sight()


## What is wrong with the step's pictures, of which there must be `count`, or "".
func problem(count: int) -> String:
	if _problem == "" and _pictures != count:
		return "%d pictures were taken over drawn frames, not %d" % [_pictures, count]
	return _problem


func _grab() -> Variant:
	var hook: AcceptanceFrameHook = _runner.frame_hook()
	if hook == null:
		return "no picture before the frame work"
	_pictures += 1
	var now: Dictionary[int, String] = _in_sight()
	if now.is_empty() and _problem == "":
		_problem = "picture %d has no words" % _pictures
	for id: int in now:
		if _problem == "" and _stood.get(id, "") != now[id]:
			_problem = "picture %d was taken in the frame that wrote \"%s\"" % [_pictures, now[id]]
	return "a stand-in for the renderer"


func _in_sight() -> Dictionary[int, String]:
	var found: Dictionary[int, String] = {}
	for node: Node in _runner.main.find_children("*", "Label3D", true, false):
		var label: Label3D = node as Label3D
		if label.text != "" and _shown(label):
			found[label.get_instance_id()] = label.text
	return found


## `is_visible_in_tree` for a scene that is in no tree.
static func _shown(node: Node) -> bool:
	while node != null:
		if node is Node3D and not (node as Node3D).visible:
			return false
		node = node.get_parent()
	return true
