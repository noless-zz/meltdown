class_name DevMenu
extends DevMenuDrawn

## The in-headset development menu (#753, part 2 of #748): a small panel of
## text lines so the owner can choose the control
## scheme (#778), the hand and pitch settings (#790), the comfort preset (#805),
## the break reminder (#821), the 120 Hz option (#852), the swivel chair (#853),
## what to fly, and restart, without adb, and the waiting update. `DevMenuWiring` (#763)
## opens it on a tap of the left menu button and acts on what it returns.
##
## It is hung under the rig origin and `place` puts it where the head looks
## as it opens (#1206): its centre `distance_m` along the head's forward
## direction, moved by `offset_m` (both from `dev_menu.json`), its rows
## centred on that point and its face turned to the head, upright. It stays
## still while the head looks around it, and once the head turns more than
## `ViewFollow.FOLLOW_DEG` away, or steps away from it, it eases back in front
## of the view (owner's request: it follows the pilot's view, not the seat).
## It appears and goes without a fade, pauses nothing and moves no view
## (CMF-8). It draws over everything: no depth test, a render priority just
## under the fade quad's.
##
## Entries come from `DevMenuSpec` (ARC-4); what each press does is
## `DevMenuModel`. It shows one list at a time, the top list or a section,
## and at most `max_rows_visible` of its rows (#1301, `DevMenuRows`). Each row
## has its icon from the base's set and its value drawn, not written: a
## switch, marks or a bar (#1458, `DevMenuRow`); only the highlighted row adds
## the value's words and note. The rows stand on a plate in the base screens'
## colour (`DevMenuLook`). Neither ever touches the simulation (MP-2, ARC-3).
## At the home base it opens above the station screens at the base place's
## height and distance from the pilot's eye, wherever in the base he stands
## (#3037), turned to where the head looks (`DevMenuBasePlace`, #1548), and
## outside the mine whatever
## would draw over its plate from behind is hidden while it shows (`DevMenuCover`).
##
## Its rows and plate are drawn by its base, `DevMenuDrawn` (#3109), whose own
## base is the words' look and row texts, `DevMenuText` (#2078).
## Its Remarks entry opens the Remarks page in its place (#2831,
## `DevMenuRemarksPage`), which takes the named actions until its Back.

const NODE_NAME: String = "DevMenu"
## The head pose `DevMenuWiring` uses without a rig camera: the rig origin.
const DEFAULT_HEAD: Transform3D = Transform3D.IDENTITY

## Moves the highlight to the row the aiming hand points at (#1550).
var pointing: DevMenuPointing = DevMenuPointing.new()
## Where it opens at the home base, and what it hides behind its plate (#1548).
var base_place: DevMenuBasePlace = DevMenuBasePlace.load_file()
var cover: DevMenuCover = DevMenuCover.new()
## Brings it back in front of the view once the head turns away (`ViewFollow`).
var follow: ViewFollow = ViewFollow.new()
## The head pose the last `place` was given, for the cover without a rig camera.
var _head: Transform3D = DEFAULT_HEAD


## A closed menu from `spec`, offering the level files at `level_paths`.
func _init(spec: DevMenuSpec = DevMenuSpec.load_file(),
		level_paths: Array[String] = DevMenuLevels.files()) -> void:
	super(spec, level_paths)
	name = NODE_NAME
	visible = false


## Shows the menu with the level `source`, the control `scheme`,
## the hand and pitch settings, the comfort preset and the break reminder's
## on/off in use selected; `custom_base` > 0 offers the custom comfort mode (#837).
func open(source: String, scheme: String = "", left_handed: bool = false,
		invert_pitch: bool = false, comfort_number: int = ComfortPresetFiles.START_NUMBER,
		break_on: bool = true, custom_base: int = 0) -> void:
	model.open(source, scheme, left_handed, invert_pitch, comfort_number, break_on,
		custom_base)
	pointing.reset()
	remarks.close()
	visible = true
	_refresh()


## Puts the menu in front of `head`, a pose in the parent's (the rig's) space;
## at the home base, at the base place turned to where the head looks (#1548).
func place(head: Transform3D) -> void:
	_head = head
	follow.reset()
	transform = target(head)


## Where the menu belongs in front of `head`: `distance_m` along its forward
## direction, or at the home base the base place in front of the eye on the
## head's heading, so it stays above the station screens (#1548) whichever way
## the pilot looks and wherever he walked or hopped to (#3037).
func target(head: Transform3D) -> Transform3D:
	if model.place == DevMenuPlaces.BASE and DevMenuBasePlace.room_shows(get_parent()):
		return base_place.placement(ViewFollow.level(head))
	return placement(head, model.spec.distance_m, model.spec.offset_m)


## The menu's transform for `head`: centred `distance_m` along the head's
## forward direction, then `offset_m` to the right and up across the view;
## facing the head with the room's up kept up, so a tilted head does not
## tilt the text.
static func placement(head: Transform3D, distance_m: float, offset_m: Vector2) -> Transform3D:
	var forward: Vector3 = -head.basis.z.normalized()
	var up: Vector3 = Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.99 else head.basis.y.normalized()
	var facing: Basis = Basis.looking_at(forward, up)
	var centre: Vector3 = head.origin + forward * distance_m \
		+ facing.x * offset_m.x + facing.y * offset_m.y
	return Transform3D(facing, centre)


## Hides the menu; it keeps its choices for the next `open`.
func close() -> void:
	visible = false
	remarks.close()
	cover.uncover()  # What it hid behind the plate comes back (#1548).
	model.close()  # Back to the top list; cancels the Return to base confirm step (#1246).


## One frame of named actions while open (see `DevMenuModel.press`). The row
## the aiming hand points at is highlighted first, so a confirm acts on it
## (`DevMenuPointing`, #1550, on the Remarks page too, #2871), and again once a press has changed the list.
## Returns what was confirmed, or ""; closed, it ignores input and returns "".
func update(held: Dictionary) -> String:
	if not visible:
		return ""
	var result: String = ""
	pointing.follow(self, held)
	if remarks.visible:
		if remarks.update(held):
			model.press(held)  # Back on the menu: the press that left the page is not a new one.
			_refresh()
	else:
		result = model.press(held)
		if result == DevMenuModel.REMARKS:
			remarks.open(held)
		_refresh()
	if visible and pointing.follow(self):  # The rows' places are the new list's only after the first refresh.
		if remarks.visible:
			remarks.refresh()
		else:
			_refresh()
	if visible:
		var head: Transform3D = eye()
		transform = follow.step(transform, target(head), head)
	return result


## Hides what would draw over the plate (`DevMenuCover`): the frame's last work, so the
## words the shaft panel or the base writes this frame are covered in it (#3302).
func cover_behind() -> void:
	if visible:
		cover.follow(self, _plate, eye(), model.place)


## The head's pose in the parent's space: the rig camera's, or the last `place`'s.
func eye() -> Transform3D:
	var camera: Node3D = get_parent().get_node_or_null("Camera") as Node3D if get_parent() != null else null
	return camera.transform if camera != null else _head


## Names the waiting build on the update entry, or hides it with "" (#763),
## with its download's `progress` drawn on the entry (#1652).
func set_update(version: String, busy: bool, progress: UpdateProgress = null) -> void:
	model.set_update(version, busy, progress)
	redraw()


## Draws the rows again after a value changed outside `update`; nothing while closed.
func redraw() -> void:
	if visible:
		_refresh()
