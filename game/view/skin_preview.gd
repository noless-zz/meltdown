class_name SkinPreview
extends Node

## The skin preview scene (`skin_preview.tscn`, #1815, SKN-5, PLT-4, decision
## record 0014): shows a skin pack on the game's own assets and lighting in the
## desktop flat build, one view at a time, so a pack can be judged on the PC
## and screenshotted in CI before it goes to the headset.
##
##     godot --path game res://view/skin_preview.tscn -- --skin=<id> --skin-root=<folder>
##
## `--skin` is the pack id (`default` without it). `--skin-root` is the folder
## holding the pack's folder; without it the pack is looked for in the build,
## then in the game's storage. `--test-image` shows the test picture
## (`SkinTestImage`, #1954) on the surfaces it fills, so which way a pack's
## image lies is seen at a glance; it stands in for `--skin` and `--skin-root`. The pack goes through `Skins.apply`, so a pack
## the game would refuse is refused here with the same reason, the reason is
## shown and `default` stays (SKN-3). The views and their camera poses are data
## (`SkinPreviewViews`, ARC-4); `SkinPreviewStage` draws them. Right and Left
## arrows step through the views, E switches between normal and emergency
## lighting where the view has both.
##
## T switches the shown pack between the candidate and `default` live, through
## `Skins.apply`, without rebuilding the scene (#1816); the caption says which
## is shown. A panel over the view (P hides it) lists, as pass or fail with the
## measured value, the candidate's texture memory against the budget and the
## pack loader's own checks (`SkinPreviewPanel`). The panel is drawn inside
## the view's `SubViewport`, so an acceptance screenshot of the view holds it.
##
## The 3D view draws in its own `SubViewport` with its own world, so the scene
## can also be opened inside the running game by an acceptance check without
## mixing into the mine. Presentation only (ARC-3, SKN-2): nothing here reads
## or writes simulation state.

const SKIN_ARG: String = "--skin="
const ROOT_ARG: String = "--skin-root="
const TEST_IMAGE_ARG: String = "--test-image"
## The sibling node whose `build(preset)` makes the cockpit (`xr/`).
const COCKPIT_NODE: String = "Cockpit"
const KEY_NEXT: Key = KEY_RIGHT
const KEY_BACK: Key = KEY_LEFT
const KEY_LIGHTING: Key = KEY_E
const KEY_TOGGLE: Key = KEY_T
const KEY_PANEL: Key = KEY_P

## Why the asked pack was refused ("" when it was taken), and why the views
## file was refused ("" when it was read).
var refusal: String = ""
var views_error: String = ""
## The pack asked for, and from where ("" for the build, then storage).
var asked_skin: String = Skins.DEFAULT_ID
var asked_root: String = ""
## True while `default` is shown in place of the candidate (T).
var showing_default: bool = false
## The candidate's panel rows (`SkinPreviewPanel.rows`), read when opened.
var panel_rows: Array[Dictionary] = []

var _container: SubViewportContainer = null
var _viewport: SubViewport = null
var _stage: SkinPreviewStage = null
var _label: Label = null
var _panel: PanelContainer = null
var _panel_text: Label = null
var _index: int = 0
var _opened: bool = false


func _init() -> void:
	_container = SubViewportContainer.new()
	_container.name = "View"
	_container.stretch = true
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.name = "Viewport"
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_container.add_child(_viewport)
	_stage = SkinPreviewStage.new()
	_stage.name = "Stage"
	_viewport.add_child(_stage)
	_build_panel()
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Caption"
	add_child(layer)
	_label = Label.new()
	_label.name = "Label"
	_label.position = Vector2(16.0, 12.0)
	layer.add_child(_label)


func _ready() -> void:
	if not _opened:
		open(OS.get_cmdline_user_args())


## {"skin": id, "root": folder or "", "test_image": bool} from the command
## line's user arguments.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var asked: Dictionary = {"skin": Skins.DEFAULT_ID, "root": "", "test_image": false}
	for arg: String in args:
		if arg == TEST_IMAGE_ARG:
			asked["test_image"] = true
		elif arg.begins_with(SKIN_ARG) and arg.length() > SKIN_ARG.length():
			asked["skin"] = arg.substr(SKIN_ARG.length()).strip_edges()
		elif arg.begins_with(ROOT_ARG):
			asked["root"] = arg.substr(ROOT_ARG.length()).strip_edges()
	return asked


## Reads the views, applies the pack `args` ask for and shows the first view
## under normal lighting. Returns "" or what went wrong; a refused pack is not
## an error, it is shown with `default`.
func open(args: PackedStringArray, views_path: String = SkinPreviewViews.DEFAULT_FILE) -> String:
	_opened = true
	var asked: Dictionary = parse_args(args)
	var cockpit: Node = get_node_or_null(COCKPIT_NODE)
	if cockpit != null and cockpit.has_method("build"):
		_stage.cockpit_builder = Callable(cockpit, "build")
	if asked["test_image"]:
		var written: String = SkinTestImage.write_pack()
		if written != "":
			push_warning("skin preview: the test image: %s" % written)
		_use(SkinTestImage.ID, SkinTestImage.ROOT)
	else:
		_use(asked["skin"], asked["root"])
	var views: Dictionary = SkinPreviewViews.load_file(views_path)
	views_error = String(views.get("error", ""))
	if views_error != "":
		push_warning("skin preview: %s" % views_error)
		_caption()
		return views_error
	_stage.use_views(views)
	_index = 0
	return show_view(0, SkinPreviewViews.NORMAL)


## Shows the test picture (`SkinTestImage`) as the candidate on the view
## already built. Returns "" or why it could not be shown.
func use_test_image() -> String:
	var written: String = SkinTestImage.write_pack()
	if written != "":
		return written
	_use(SkinTestImage.ID, SkinTestImage.ROOT)
	_caption()
	return refusal


## The views of the data file, in order.
func views() -> Array[Dictionary]:
	return _stage.views()


## Shows view number `index` (wrapping) under `wanted` lighting. "" or why not.
func show_view(index: int, wanted: String) -> String:
	var list: Array[Dictionary] = views()
	if list.is_empty():
		return "no views"
	_index = posmod(index, list.size())
	var problem: String = _stage.show_view(String(list[_index]["id"]), wanted)
	_caption()
	return problem


## Shows `default` in place of the candidate, or the candidate again, on the
## view already built: `Skins.apply` redresses its materials live. Returns ""
## or why the candidate was refused this time.
func toggle_default() -> String:
	showing_default = not showing_default
	var problem: String = Skins.apply(Skins.DEFAULT_ID if showing_default else asked_skin, asked_root)
	_caption()
	return problem


## Shows or hides the pass / fail panel.
func show_panel(shown: bool) -> void:
	_panel.visible = shown


func panel_shown() -> bool:
	return _panel.visible


func panel_text() -> String:
	return _panel_text.text


func stage() -> SkinPreviewStage:
	return _stage


func viewport() -> SubViewport:
	return _viewport


## Draws at a fixed `size` and hides the on-screen copy: for an acceptance
## check, where the game's own view must stay on screen.
func draw_off_screen(size: Vector2i) -> void:
	_container.stretch = false
	_container.remove_child(_viewport)
	add_child(_viewport)
	# Set after the move: a container stops its viewports' updates when hidden.
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.size = size
	_container.visible = false


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_NEXT:
		show_view(_index + 1, _stage.lighting)
	elif key.keycode == KEY_BACK:
		show_view(_index - 1, _stage.lighting)
	elif key.keycode == KEY_LIGHTING:
		var other: String = SkinPreviewViews.NORMAL if _stage.lighting == SkinPreviewViews.EMERGENCY \
				else SkinPreviewViews.EMERGENCY
		show_view(_index, other)
	elif key.keycode == KEY_TOGGLE:
		toggle_default()
	elif key.keycode == KEY_PANEL:
		show_panel(not panel_shown())


## Puts pack `id` from `root` in use as the candidate.
func _use(id: String, root: String) -> void:
	asked_skin = id
	asked_root = root
	refusal = Skins.apply(asked_skin, asked_root)
	showing_default = false
	panel_rows = SkinPreviewPanel.rows(asked_skin, asked_root)
	_panel_text.text = SkinPreviewPanel.text(asked_skin, panel_rows)


func _caption() -> void:
	var lines: PackedStringArray = []
	lines.append("Skin %s%s" % [Skins.active_id(), "" if asked_root == "" else " from %s" % asked_root])
	lines.append("Showing default, toggled from candidate %s" % asked_skin if showing_default
			else "Showing candidate %s" % asked_skin)
	if refusal != "":
		lines.append("Refused %s: %s. Showing default." % [asked_skin, refusal])
	if views_error != "":
		lines.append("No views: %s" % views_error)
	else:
		var list: Array[Dictionary] = views()
		var view: Dictionary = list[_index]
		lines.append("View %d/%d: %s (%s), %s lighting" % [_index + 1, list.size(), view["id"],
				", ".join(PackedStringArray(view["targets"])), _stage.lighting])
		if (view["lightings"] as Array).size() < SkinPreviewViews.LIGHTINGS.size():
			lines.append("The game draws no emergency light here.")
		if _stage.problem != "":
			lines.append("Not drawn: %s" % _stage.problem)
	lines.append("Right / Left: next / previous view.  E: normal / emergency lighting.")
	lines.append("T: candidate / default.  P: show / hide the checks panel.")
	if asked_skin == SkinTestImage.ID:
		lines.append("Test image: a red arrow up on the left, a blue F on the right, when it lies right.")
	_label.text = "\n".join(lines)


## A dark panel in the view's top right corner, so its text reads over a bright tunnel.
func _build_panel() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Checks"
	_viewport.add_child(layer)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	style.set_content_margin_all(10.0)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_panel)
	_panel_text = Label.new()
	_panel_text.name = "Text"
	_panel.add_child(_panel_text)
