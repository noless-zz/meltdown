extends RefCounted

## Only `SoundFile` loads the game's sounds (#3249, AUD-1, DEV-6): a player that
## loads its own says nothing when the file is damaged, as the low-hull tone did.
## The scripts are read as text, so a new player is held to this without being
## named here.

const READER: String = "res://view/sound_file.gd"
## Folders with no players of the game: other people's code, and the tests, which
## compare with a plain load.
const SKIPPED_DIRS: Array[String] = ["res://addons", "res://tests", "res://.godot"]
## The scripts that read a sound themselves on purpose, each with why. They may
## do it on one line, with `RECORDING_CALL`, and nowhere else.
const LEFT: Dictionary[String, String] = {
	"res://xr/checklist_mic_recorder.gd": "it reads back a note the pilot has just recorded, a file of the headset",
	"res://xr/dev_menu_remarks_page.gd": "it plays a remark the pilot recorded, a file of the headset",
}
const RECORDING_CALL: String = "AudioStreamWAV.load_from_file("
## Fewer scripts than this means the walk broke, not that the game shrank.
const LEAST_SCRIPTS: int = 300

## A call that loads something: `load(`, `preload(`, `ResourceLoader.load(`, a
## threaded load or `load_from_file(`, not `reload(` or `_load(`.
const LOAD: String = "(?<![A-Za-z0-9_])(load|preload|load_threaded_[a-z]+|load_from_(file|buffer))\\s*\\("
## A load of a file that is plainly something else.
const OTHER_FILE: String = "load\\s*\\(\\s*\"[^\"]*\\.(gd|tscn|tres|res|gdshader|json|png|jpg|svg|glb)\""
## A load on another class than the resource loader or a sound, such as `Image.`.
const OTHER_CLASS: String = "(?<![A-Za-z0-9_])(?!ResourceLoader|AudioStream)[A-Z][A-Za-z0-9_]*\\.load"
## What a script that has to do with sounds mentions.
const SOUND: String = "AudioStream|\\.(wav|ogg|mp3)\"|(?i:load[a-z_]*\\s*\\([^)]*sound)"


static func _has(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null


## The lines of `source`, trimmed, on which it may load a sound itself. In a
## script that has to do with sounds every load counts unless it is plainly
## of something else, since the path is mostly in a variable.
static func _sound_loads(source: String) -> PackedStringArray:
	var code: PackedStringArray = PackedStringArray()
	for line: String in source.split("\n"):
		if not line.strip_edges().begins_with("#"):
			code.append(line.strip_edges())
	var found: PackedStringArray = PackedStringArray()
	if not _has(SOUND, "\n".join(code)):
		return found
	for line: String in code:
		if _has(LOAD, line) and not _has(OTHER_FILE, line) and not _has(OTHER_CLASS, line):
			found.append(line)
	return found


static func _scripts(dir: String, into: PackedStringArray) -> void:
	if SKIPPED_DIRS.has(dir):
		return
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			into.append(dir.path_join(file))
	for folder: String in DirAccess.get_directories_at(dir):
		_scripts(dir.path_join(folder), into)


func test_no_other_script_loads_a_sound() -> String:
	var scripts: PackedStringArray = PackedStringArray()
	_scripts("res://", scripts)
	if scripts.size() < LEAST_SCRIPTS or not scripts.has(READER):
		return "only %d scripts were looked through" % scripts.size()
	var problems: PackedStringArray = PackedStringArray()
	for path: String in scripts:
		var found: PackedStringArray = _sound_loads(FileAccess.get_file_as_string(path))
		if LEFT.has(path):
			if found.size() != 1 or not found[0].contains(RECORDING_CALL):
				problems.append("%s is left because %s, but loads %s" % [path, LEFT[path], found])
		elif path == READER:
			if found.size() != 1:
				problems.append("the search finds %s in SoundFile" % [found])
		elif not found.is_empty():
			problems.append("%s loads a sound without SoundFile: %s" % [path, found])
	for path: String in LEFT:
		if not scripts.has(path):
			problems.append("%s is left, but is gone" % path)
	return "; ".join(problems)


func test_the_search_knows_a_sound_load_from_another() -> String:
	var loads: Array[String] = [
		"var _stream: AudioStream = null\n_stream = load(table.sound) as AudioStream if ResourceLoader.exists(table.sound) else null",
		"extends AudioStreamPlayer\nfunc _init() -> void:\n\tstream = load(SOUND)",
		"const TONE: AudioStream = preload(\"res://data/audio/hub_back.wav\")",
		"const TONE: String = \"res://data/audio/hub_back.wav\"\nvar tone: Resource = ResourceLoader.load(TONE)",
		"var tone: Resource = load(table.sound)",
		"var player: AudioStreamPlayer3D = null\nResourceLoader.load_threaded_request(path)",
		"var tone: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_file(path)",
	]
	for source: String in loads:
		if _sound_loads(source).size() != 1:
			return "not found: %s" % source
	var others: Array[String] = [
		"var stream: AudioStream = SoundFile.read(path)",
		"var player: AudioStreamPlayer = null\n# It used to load(path) here.",
		"var player: AudioStreamPlayer = null\nconst Files := preload(\"res://view/looks.gd\")",
		"var clip: AudioStreamWAV = null\nvar image: Image = Image.load_from_file(path)",
		"var clip: AudioStreamWAV = null\n_reload()\nreload(1)\nvar table: MenuSoundTable = MenuSoundTable.load_file()",
		"_shader = load(SURFACE_SHADER) as Shader",
	]
	for source: String in others:
		if not _sound_loads(source).is_empty():
			return "found by mistake: %s" % source
	return ""
