class_name SkinPreviewShots
extends RefCounted

## The frame work of the `skin_preview` check (#1815, SKN-5, DEV-6, decision
## record 0005): opens the skin preview scene (`view/skin_preview.tscn`) with
## `default` inside the running game, drawing off screen at `SHOT_SIZE`, and
## shows every view under every lighting it lists, in data order. Each one
## waits `SETTLE_FRAMES` drawn frames and saves what the preview's own viewport
## drew as `<step id>_<view>_<lighting>.png` under `m6/`, with the checks panel
## hidden. Then two more on the first view (#1816): `<step id>_toggled_default`
## after T switched the pack to `default`, and `<step id>_panel` with the
## candidate back and the pass / fail panel shown. Last, every view the test
## picture (`SkinTestImage`) shows on again with it as the candidate, the mine
## tunnel and room (#1955), the home base views (#1954) and the rooms between
## flights (#2726),
## `<step id>_test_image_<view>`, so which way a pack's image lies on the
## walls and floors is seen at a glance. On a headless display
## nothing is drawn: no file is written and every shot says skipped.
## The scene is freed and `default` put back when the step ends, whatever
## happened.

const SCENE: String = "res://view/skin_preview.tscn"
const SHOT_FOLDER: String = "m6"
const SHOT_SIZE: Vector2i = Vector2i(1280, 720)
## Drawn frames to wait after a view is built, so its first frame (shader
## compiles, the walls' detail fade) is not the one saved.
const SETTLE_FRAMES: int = 4
const TOGGLED: String = "toggled_default"
const PANEL: String = "panel"
const TEST_IMAGE: String = "test_image"

## Why the work could not be done, or "".
var error: String = ""
var done: bool = false
## Whether any frame was really drawn.
var drawn: bool = false
## Each shot taken: {"shot", "problem", "screenshot"}.
var shown: Array[Dictionary] = []
## Every shot to take: "<view>_<lighting>" for each view and lighting the data
## lists, then `TOGGLED` and `PANEL`, then "test_image_<view>" for each view
## the test picture shows on.
var wanted: Array[String] = []

var _preview: SkinPreview = null
var _hook: AcceptanceFrameHook = null
var _runner: AcceptanceRunner = null
var _step_id: String = ""
var _index: int = 0
var _frames: int = 0
## Per entry of `wanted`: {"view": index, "lighting", "toggled": bool, "panel": bool,
## "test_image": bool}.
var _plan: Array[Dictionary] = []


## Opens the preview in the runner's scene and starts showing the views.
static func start(runner: AcceptanceRunner, step_id: String, hook: AcceptanceFrameHook) -> SkinPreviewShots:
	var work: SkinPreviewShots = SkinPreviewShots.new()
	if runner == null or runner.main == null:
		return work._fail("no scene to open the preview in")
	var scene: PackedScene = load(SCENE) as PackedScene
	if scene == null:
		return work._fail("%s could not be loaded" % SCENE)
	work._preview = scene.instantiate() as SkinPreview
	work._hook = hook
	work._runner = runner
	work._step_id = step_id
	hook.on_end(func() -> void: work.cleanup())  # Also holds the work until the step ends.
	work._preview.draw_off_screen(SHOT_SIZE)
	# Opened before it joins the tree, so its `_ready` does not read the game's command line.
	var problem: String = work._preview.open(PackedStringArray(["%s%s" % [SkinPreview.SKIN_ARG, Skins.DEFAULT_ID]]))
	runner.main.add_child(work._preview)
	if problem != "":
		return work._fail("the preview did not open: %s" % problem)
	if work._preview.refusal != "":
		return work._fail("default was refused: %s" % work._preview.refusal)
	work._make_plan()
	work._show_next()
	return work


## Frees the preview and puts `default` back.
func cleanup() -> void:
	if _preview != null and is_instance_valid(_preview):
		if _preview.get_parent() != null:
			_preview.get_parent().remove_child(_preview)
		_preview.free()
	_preview = null
	_hook = null  # The hook holds this work in its results; let go of it in turn.
	_runner = null
	Skins.apply(Skins.DEFAULT_ID)


func _fail(why: String) -> SkinPreviewShots:
	error = why
	done = true
	return self


func _make_plan() -> void:
	var views: Array[Dictionary] = _preview.views()
	for index: int in views.size():
		for lighting: String in views[index]["lightings"]:
			wanted.append("%s_%s" % [views[index]["id"], lighting])
			_plan.append({"view": index, "lighting": lighting, "toggled": false, "panel": false, "test_image": false})
	wanted.append(TOGGLED)
	_plan.append({"view": 0, "lighting": SkinPreviewViews.NORMAL, "toggled": true, "panel": false, "test_image": false})
	wanted.append(PANEL)
	_plan.append({"view": 0, "lighting": SkinPreviewViews.NORMAL, "toggled": false, "panel": true, "test_image": false})
	for index: int in views.size():
		if SkinTestImage.shows_on(views[index]):
			wanted.append("%s_%s" % [TEST_IMAGE, views[index]["id"]])
			_plan.append({"view": index, "lighting": SkinPreviewViews.NORMAL, "toggled": false, "panel": false,
				"test_image": true})


func _show_next() -> void:
	if _index >= wanted.size():
		done = true
		return
	var shot: Dictionary = _plan[_index]
	_preview.show_panel(shot["panel"])
	if _preview.showing_default != bool(shot["toggled"]):
		_preview.toggle_default()
	var problem: String = ""
	if shot["test_image"] and _preview.asked_skin != SkinTestImage.ID:
		problem = _preview.use_test_image()
	if problem == "":
		problem = _preview.show_view(int(shot["view"]), shot["lighting"])
	if problem == "" and shot["test_image"] and Skins.active_id() != SkinTestImage.ID:
		problem = "the test image is not in use: %s is" % Skins.active_id()
	if problem == "" and _preview.stage().lighting != shot["lighting"]:
		problem = "%s showed %s lighting, not %s" % [wanted[_index], _preview.stage().lighting, shot["lighting"]]
	if problem == "" and shot["toggled"] and Skins.active_id() != Skins.DEFAULT_ID:
		problem = "T left %s in use, not default" % Skins.active_id()
	if problem == "" and shot["panel"] and (not _preview.panel_shown() or _preview.panel_rows.is_empty()):
		problem = "the checks panel is not shown"
	if problem != "":
		shown.append({"shot": wanted[_index], "problem": problem, "screenshot": "not taken"})
		_index += 1
		_show_next()
		return
	_frames = 0
	_hook.next_drawn_frame(_settled)


func _settled(was_drawn: bool, _at_usec: int) -> void:
	if _preview == null:
		return
	_frames += 1
	if was_drawn and _frames < SETTLE_FRAMES:
		_hook.next_drawn_frame(_settled)
		return
	drawn = drawn or was_drawn
	shown.append({"shot": wanted[_index], "problem": "",
		"screenshot": _screenshot(was_drawn, "%s_%s.png" % [_step_id, wanted[_index]])})
	_index += 1
	_show_next()


## Saves what the preview's viewport last drew; nothing is forced, as the frame hook asks.
func _screenshot(was_drawn: bool, file: String) -> String:
	if not was_drawn:
		return "skipped %s: headless display, nothing is drawn" % file
	var image: Image = _preview.viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return "skipped %s: the viewport gave no image" % file
	var folder: String = _runner.screenshots.dir.path_join(SHOT_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(file)
	var saved: Error = image.save_png(path)
	return path if saved == OK else "skipped %s: cannot write %s: %s" % [file, path, error_string(saved)]
