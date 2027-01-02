class_name PictureFrameScan
extends RefCounted

## Reads the acceptance scripts for checks that save a picture in the frame that changed
## the scene (#3303, DEV-6): a `Label3D` builds its letters as the frame ends, so such a
## picture has no words (`AcceptancePicture`). Flying every step would take the tests ten
## minutes more, and headless most of them never ask for their picture.
##
## Each function is followed in the order it is written, into the acceptance functions it
## calls. A lambda, or a function handed over by name, runs later and is read by itself.
## A check without frame work is judged in one frame, so any picture it takes is named.

const DIR: String = "res://acceptance"
## Two steps of `AcceptanceDrawnBase`, not one: what it is given is shown in the first.
const OVER_FRAMES: String = "show_and_take"
## What draws or saves a picture.
const TAKES: String = "(?:\\w+\\.)?(?:save_png|force_draw)\\("
## What can put words in sight or change them: frames flown, a preset, the base, a node.
const CHANGES: String = "\\b(?:advance_frame|apply_controls|set_comfort_preset|use_level)\\b" \
	+ "|\\w*\\.(?:add_child|open_for|press|show_\\w+)\\(|\\b(?!\\w*Access\\.)\\w+\\.open\\(|\\.(?:text|visible) = (?!false)"

## What following a function can come to.
const UNCHANGED: int = 0
const CHANGED: int = 1
const TOOK: int = 2
## What a lambda's own name has after its function's.
const LAMBDA: String = "'s lambda "

## Each script's functions without comments, by name, then by path.
var _functions: Dictionary[String, Dictionary] = {}
## Each script's other acceptance scripts by the name it has for them, by path.
var _named: Dictionary[String, Dictionary] = {}
var _classes: Dictionary[String, String] = {}
## What following a function came to, by script, name and whether the scene had changed.
var _came: Dictionary[String, int] = {}
var _token: RegEx = null
var _typed: RegEx = null


func _init() -> void:
	_token = RegEx.create_from_string("(?<takes>%s)|(?<changes>%s)|(?:\\b(?<on>\\w+)\\.)?\\b(?<call>\\w+)\\(" % [TAKES, CHANGES])
	_typed = RegEx.create_from_string("\\b(\\w+): ([A-Z]\\w+)")
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if str(entry["path"]).begins_with(DIR):
			_classes[entry["class"]] = entry["path"]


## Where `check` takes a picture in the frame of a change, or "" when it does not.
func found_in(check: String) -> String:
	var judge: Callable = AcceptanceCheckFiles.judges()[check]
	var path: String = (judge.get_object() as GDScript).resource_path
	if not AcceptanceCheckFiles.frame_work().has(check):
		return "its judge" if _reaches_picture(path, judge.get_method(), {}) else ""
	var paths: Array[String] = [path]
	for other: String in _others(path):
		paths.append(other)
	for each: String in paths:
		for name: String in _read(each):
			if _follow(each, name, false, []) == TOOK:
				return "%s of %s" % [name, each.get_file()]
	return ""


## Follows `name` from a scene that `changed` in this frame or not: `TOOK` when a picture
## comes after a change, else whether the scene has changed by its end.
func _follow(path: String, name: String, changed: bool, above: Array[String]) -> int:
	var key: String = "%s %s %s" % [path, name, changed]
	if above.has(key):
		return CHANGED if changed else UNCHANGED
	if not _came.has(key):
		_came[key] = _follow_body(path, name, changed, above + ([key] as Array[String]))
	return _came[key]


func _follow_body(path: String, name: String, changed: bool, above: Array[String]) -> int:
	var body: String = _read(path)[name]
	var types: Dictionary[String, String] = _types(body)
	for token: RegExMatch in _token.search_all(body):
		if token.get_string("takes") != "":
			if changed:
				return TOOK
		elif token.get_string("changes") != "":
			changed = true
		else:
			var to: String = _script_of(path, token.get_string("on"), types)
			var called: String = token.get_string("call")
			if called != OVER_FRAMES and to != "" and _read(to).has(called):
				var came: int = _follow(to, called, changed, above)
				if came == TOOK:
					return TOOK
				changed = came == CHANGED
	return CHANGED if changed else UNCHANGED


## Whether `name` takes a picture at all, in what it calls or hands over.
func _reaches_picture(path: String, name: String, seen: Dictionary) -> bool:
	if seen.has(path + name):
		return false
	seen[path + name] = true
	var body: String = _read(path)[name]
	var types: Dictionary[String, String] = _types(body)
	for token: RegExMatch in _token.search_all(body):
		if token.get_string("takes") != "":
			return true
		var to: String = _script_of(path, token.get_string("on"), types)
		if to != "" and _read(to).has(token.get_string("call")) and _reaches_picture(to, token.get_string("call"), seen):
			return true
	for other: String in _read(path):
		if other.begins_with(name + LAMBDA) and _reaches_picture(path, other, seen):
			return true
	return false


## The script's functions. A lambda is taken out of its function and is one of its own.
func _read(path: String) -> Dictionary:
	if _functions.has(path):
		return _functions[path]
	var found: Dictionary[String, String] = {}
	_functions[path] = found
	_named[path] = {}
	var name: String = ""
	var lambda: String = ""
	var lambda_indent: int = -1
	for raw: String in FileAccess.get_file_as_string(path).split("\n"):
		var line: String = raw.get_slice("#", 0)
		if line.strip_edges() == "":
			continue
		if line.begins_with("const ") and line.contains("preload(\"" + DIR):
			_named[path][line.get_slice(" ", 1).trim_suffix(":")] = line.get_slice("\"", 1)
		var indent: int = line.length() - line.lstrip("\t").length()
		if indent == 0 and line.contains("func "):
			name = line.get_slice("func ", 1).get_slice("(", 0)
			found[name] = line.get_slice("(", 1)
			lambda_indent = -1
			continue
		if indent == 0 or name == "":
			continue
		if lambda_indent >= 0 and indent > lambda_indent:
			found[lambda] += "\n" + line
			continue
		lambda_indent = -1
		var at: int = line.find("func(")
		if at >= 0:
			lambda = "%s%s%d" % [name, LAMBDA, found.size()]
			lambda_indent = indent
			found[lambda] = line.substr(at + 5)
			line = line.left(at)
		found[name] += "\n" + line
	return found


## The acceptance classes `path` names.
func _others(path: String) -> Array[String]:
	var found: Array[String] = []
	var text: String = "\n".join(PackedStringArray(_read(path).values()))
	for name: String in _classes:
		if _classes[name] != path and text.contains(name + "."):
			found.append(_classes[name])
	return found


## The names `body` gives to things of an acceptance class, and which.
func _types(body: String) -> Dictionary[String, String]:
	var found: Dictionary[String, String] = {}
	for each: RegExMatch in _typed.search_all(body):
		if _classes.has(each.get_string(2)):
			found[each.get_string(1)] = _classes[each.get_string(2)]
	return found


## The script whose function is called on `on`, or "".
func _script_of(path: String, on: String, types: Dictionary[String, String]) -> String:
	if on == "" or on == "self":
		return path
	_read(path)
	return types.get(on, _named[path].get(on, _classes.get(on, "")))
