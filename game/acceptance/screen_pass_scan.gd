class_name ScreenPassScan
extends RefCounted

## The text half of the `no_screen_pass` checks (#1522, GFX-6, PRF-2, ARC-4):
## what counts as a full-screen pass, the scan of shader, material and scene
## files that `tests/test_no_screen_pass.gd` runs, and the allow list's reader.
## Split from `acceptance/checks/no_screen_pass_check.gd` to keep that file
## short (#2068); the check extends this class, so it still answers by the same
## names. It sits outside `acceptance/checks/` because every script there is
## read as a check file. Reads files only; nothing here touches a scene.

const ALLOW_FILE: String = "res://acceptance/checks/screen_pass_allow.json"
const PATTERNS: Array[String] = [
	"hint_screen_texture", "SCREEN_TEXTURE", "hint_depth_texture", "DEPTH_TEXTURE", "blend_mul",
]
const SCANNED_ROOTS: Array[String] = ["res://view", "res://xr"]
const SCANNED_EXTENSIONS: Array[String] = ["gdshader", "tres", "tscn"]


## The file a shader came from, relative to `res://`, or "" for one built in code.
static func shader_file(shader: Shader) -> String:
	return shader.resource_path.get_slice("::", 0).trim_prefix("res://")


## Each place in `text` that reads the screen or depth or multiplies the view:
## [{"line": 1-based, "pattern": ...}], comments left out.
static func scan_text(text: String) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var lines: PackedStringArray = without_comments(text).split("\n")
	for index: int in lines.size():
		for pattern: String in PATTERNS:
			if _has_word(lines[index], pattern):
				hits.append({"line": index + 1, "pattern": pattern})
	return hits


## `text` with `//` and `/* */` comments blanked and its lines kept, so line
## numbers still match. `res://` is a path, not a comment.
static func without_comments(text: String) -> String:
	var out: PackedStringArray = PackedStringArray()
	var in_block: bool = false
	var index: int = 0
	while index < text.length():
		var two: String = text.substr(index, 2)
		if in_block:
			if two == "*/":
				in_block = false
				index += 2
				continue
			out.append("\n" if text[index] == "\n" else " ")
		elif two == "/*":
			in_block = true
			index += 2
			continue
		elif two == "//" and (index == 0 or text[index - 1] != ":"):
			var end: int = text.find("\n", index)
			index = text.length() if end < 0 else end
			continue
		else:
			out.append(text[index])
		index += 1
	return "".join(out)


## Every problem in the files under `roots`: "file:line: pattern" for each place
## not allowed, and a line for each allowed file that no longer does any.
static func scan_files(roots: Array[String], allow: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	if str(allow["error"]) != "":
		return ["%s: %s" % [ALLOW_FILE, allow["error"]]]
	var allowed_files: Dictionary = allow["files"]
	var still_needed: Dictionary = {}
	for path: String in files_under(roots):
		var file: String = path.trim_prefix("res://")
		var hits: Array[Dictionary] = scan_text(FileAccess.get_file_as_string(path))
		if hits.is_empty():
			continue
		if allowed_files.has(file):
			still_needed[file] = true
			continue
		for hit: Dictionary in hits:
			problems.append("%s:%d: %s" % [file, hit["line"], hit["pattern"]])
	for file: String in allowed_files:
		if not still_needed.has(file):
			problems.append("%s is allowed for #%d but no longer reads the screen or depth or uses blend_mul; remove its entry" % [
				file, allowed_files[file]])
	return problems


## The shader, material and scene files under `roots`, sorted.
static func files_under(roots: Array[String]) -> Array[String]:
	var found: Array[String] = []
	var pending: Array[String] = roots.duplicate()
	while not pending.is_empty():
		var dir: String = pending.pop_back()
		for sub: String in DirAccess.get_directories_at(dir):
			pending.append(dir.path_join(sub))
		for file: String in DirAccess.get_files_at(dir):
			if SCANNED_EXTENSIONS.has(file.get_extension()):
				found.append(dir.path_join(file))
	found.sort()
	return found


## {"files": {file under res:// -> issue}, "error": ""} from an allow list file.
static func load_allow(path: String) -> Dictionary:
	return parse_allow(FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else "")


## As `load_allow`, from the file's text; an entry needs a file and the issue
## that will remove it.
static func parse_allow(text: String) -> Dictionary:
	var files: Dictionary = {}
	var json: JSON = JSON.new()
	var parsed: Variant = json.data if json.parse(text) == OK else null
	if not parsed is Dictionary or not (parsed as Dictionary).get("allowed") is Array:
		return {"files": files, "error": "needs an \"allowed\" list"}
	for entry: Variant in (parsed as Dictionary)["allowed"]:
		if not entry is Dictionary:
			return {"files": {}, "error": "an entry is not an object"}
		var file: Variant = (entry as Dictionary).get("file")
		var issue: Variant = (entry as Dictionary).get("issue")
		if not file is String or (file as String).is_empty():
			return {"files": {}, "error": "an entry has no file"}
		if not (issue is float or issue is int) or int(issue) <= 0 or float(issue) != floorf(float(issue)):
			return {"files": {}, "error": "%s names no issue that will remove it" % file}
		files[file] = int(issue)
	return {"files": files, "error": ""}


static func _has_word(line: String, word: String) -> bool:
	var at: int = line.find(word)
	while at >= 0:
		var before: bool = at == 0 or not _is_word_char(line[at - 1])
		var end: int = at + word.length()
		var after: bool = end >= line.length() or not _is_word_char(line[end])
		if before and after:
			return true
		at = line.find(word, at + 1)
	return false


static func _is_word_char(character: String) -> bool:
	return character == "_" or (character >= "a" and character <= "z") \
		or (character >= "A" and character <= "Z") or (character >= "0" and character <= "9")

