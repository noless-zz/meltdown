class_name AcceptanceFrameWarm
extends RefCounted

## Warms a frame_budget step's shaders and pipelines before its measured
## window (#1953, PRF-1, PRF-2): on the first flown frame of the step it puts
## a `MaterialWarm` under the camera holding a piece of every kind the scene
## draws (the test tunnel or level, the cockpit, the rig) and of every kind
## a flight builds only when it first appears (`AcceptanceWarmSamples`:
## weapon effects, robots, salvage, pickup marks). The pieces sit behind the
## fade overlay, which is held black while they show, so the pilot sees a
## short fade and the step's settle frames take any first-use compile.
## On a preset with the climb view a picture viewport made like the climb
## view's draws the pieces as well, for the pipelines only it uses
## (`AcceptancePictureWarm`, #2378).
## After `warm_frames` frames the pieces go and the fade is the scene's again.
##
## The settings are a data file (ARC-4). A unit test pins that the warm-up
## ends inside every shipped frame step's settle period even at 120 Hz, so it
## never lands in a measured frame. View only: nothing here writes simulation
## state (ARC-3, MP-2).

const WARM_PATH: String = "res://acceptance/frame_warm.json"
const KEYS: Array[String] = ["warm_frames", "distance_m", "piece_m"]
const MOST_FRAMES: int = 600
const CAMERA_PATH: String = "XRRig/Camera"
const MEASUREMENT_KEY: String = "warmed_kinds"
const PICTURE_KEY: String = "warmed_climb_view"

var warm_frames: int = 0
## How far in front of the eyes the pieces sit: past the fade overlay.
var distance_m: float = 0.0
var piece_m: float = 0.0
var error: String = ""
## The pieces while they show; null before and after.
var node: MaterialWarm = null
## Kinds warmed, once started.
var kinds: int = 0
## The climb view's picture while it draws the pieces; null without one.
var picture: AcceptancePictureWarm = null
## Whether a picture was warmed too, once started.
var warmed_picture: bool = false

var _frames_left: int = 0
var _started: bool = false


## The warm-up for `step`, or null when it has no frame_budget check.
static func for_step(step: AcceptanceStep, path: String = WARM_PATH) -> AcceptanceFrameWarm:
	return load_file(path) if step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET) else null


## The settings at `path`; a bad file sets `error` and nothing is warmed.
static func load_file(path: String = WARM_PATH) -> AcceptanceFrameWarm:
	var warm: AcceptanceFrameWarm = AcceptanceFrameWarm.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(data) != TYPE_DICTIONARY:
		warm.error = "%s: must be a JSON object" % path
		return warm
	for key: Variant in data:
		if not KEYS.has(key):
			warm.error = "%s: unknown key \"%s\"" % [path, key]
			return warm
	for key: String in KEYS:
		if typeof(data.get(key)) != TYPE_FLOAT and typeof(data.get(key)) != TYPE_INT:
			warm.error = "%s: %s must be a number" % [path, key]
			return warm
	warm.warm_frames = int(data["warm_frames"])
	warm.distance_m = float(data["distance_m"])
	warm.piece_m = float(data["piece_m"])
	if warm.warm_frames < 1 or warm.warm_frames > MOST_FRAMES:
		warm.error = "%s: warm_frames must be 1 to %d" % [path, MOST_FRAMES]
	elif warm.distance_m <= FadeOverlay.DISTANCE or warm.distance_m > 1.0:
		warm.error = "%s: distance_m must be past the fade overlay's %s m and at most 1" % [path, FadeOverlay.DISTANCE]
	elif warm.piece_m <= 0.0 or warm.piece_m > 0.05:
		warm.error = "%s: piece_m must be above 0 and at most 0.05" % path
	return warm


## After each flown frame: starts on the first, then holds the fade black
## until `warm_frames` frames have shown the pieces.
func after_tick(main: Node) -> void:
	if not _started:
		_start(main)
	if node == null:
		return
	var fade: FadeOverlay = main.get("fade_overlay") as FadeOverlay
	if fade != null:
		fade.set_alpha(1.0)  # `main.advance_frame` sets the scene's own fade again next frame.
	if picture != null:
		picture.follow()
	_frames_left -= 1
	if _frames_left <= 0:
		end()


## Whether the pieces still show.
func warming() -> bool:
	return node != null


## Takes the pieces away, once.
func end() -> void:
	if picture != null:
		picture.end()
		picture = null
	if node != null:
		if node.is_inside_tree():
			node.queue_free()
		else:
			node.free()
		node = null


## Adds what was warmed to `measurements`.
func report(measurements: Dictionary) -> void:
	measurements[MEASUREMENT_KEY] = kinds if error == "" else error
	measurements[PICTURE_KEY] = warmed_picture


## A warm-up of everything `main` draws and the samples, not yet placed.
static func gather(main: Node) -> MaterialWarm:
	var warm: MaterialWarm = MaterialWarm.new()
	warm.add_sources(main)
	var samples: Node3D = AcceptanceWarmSamples.build()
	warm.add_sources(samples)
	samples.free()
	return warm


func _start(main: Node) -> void:
	_started = true
	var camera: Node3D = main.get_node_or_null(CAMERA_PATH) as Node3D if main != null else null
	if error != "" or camera == null:
		return
	node = gather(main)
	node.build(distance_m, piece_m)
	kinds = node.kinds.size()
	camera.add_child(node)
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	picture = AcceptancePictureWarm.start(main, camera, comfort.preset if comfort != null else null)
	warmed_picture = picture != null
	_frames_left = warm_frames
