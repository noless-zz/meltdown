class_name HubFitFloat
extends Node3D

## What fits the pin chosen at the Fitting Bay, floating round that pin on the
## cradle ship as small models (#3039, CRF-4, CRF-5, CMB-1, CRW-2; the owner:
## "Fitting is via ship it self on the pins able to choose"). Each choice is the
## piece the ship itself would wear: a gun as the model it is dropped as
## (`HubShipGuns`, #2565), anything else as the ship look's piece for it (#2532),
## and a ring for the choice that empties the slot. The one selected, by the aim
## or the stick, wears a ring in the stations' frame colour and its name under it;
## what it changes is on the card beside the ship.
##
## The choices stand at one distance from the bay's eye, nearer than the ship, so
## they are all one size and nothing of the hull hides them: in rows over a pin
## below the eye and under a pin above it, clear of the card, which stands low.
##
## It hangs on `HubShipMounts`, whose materials and models it shares, and draws
## the hub text's `fit_options()` and nothing else: it reads no profile, writes no
## simulation state (MP-2) and reads no comfort setting (ARC-3). Each choice is
## made once and kept (`HubKept`, PRF-1): the stations' opening walk draws every
## slot's under the arrival fade.

const NODE_NAME: String = "Choices"
## How far from the bay's eye the choices stand, and at least how far in front of
## the pin, metres.
const AHEAD_M: float = 1.2
const BEFORE_PIN_M: float = 0.25
## Between two choices in a row and between two rows, degrees from the bay's eye.
const STEP_DEG: Vector2 = Vector2(7.0, 8.0)
const COLUMNS: int = 4
## The nearest row's middle off the pin, degrees, and the lowest a row may stand:
## the card's top edge is about 19 degrees under the eye.
const FIRST_DEG: float = 8.0
const LOWEST_DEG: float = -11.0
## A choice's size and how far the aim may pass it, metres.
const SIZE_M: float = 0.1
const PICK_M: float = 0.075
## Models are turned this far from pointing away, so their side is seen.
const TURN_DEG: float = 60.0
## The rings' width against a choice's size, and their depth against their width.
const RING: float = 1.45
const EMPTY_RING: float = 0.8
const RING_THICK: float = 0.12
## The name under the selected choice: how far under it, metres, and its size
## against the stations' open title.
const NAME_DROP_M: float = 0.083
const NAME_GROW: float = 1.2
## The mount kinds drawn as guns.
const GUN_KINDS: Array[String] = HubShipMounts.GUN_KINDS

## The choices shown now, by key, and the one selected ("" for none).
var spots: Dictionary[String, Node3D] = {}
var selected: String = ""
## The slot whose choices show, or "".
var slot: String = ""

var _mounts: HubShipMounts
var _look: Dictionary
var _screen: Dictionary
var _layers: int
var _kept: HubKept = HubKept.new()
var _ring: MeshInstance3D
var _name: Label3D


## The choices hung on the mounts of `room`'s ship, or null.
static func of(room: Node) -> HubFitFloat:
	var mounts: HubShipMounts = HubShipMounts.of(room)
	return mounts.get_node_or_null(NODE_NAME) as HubFitFloat if mounts != null else null


## Draws hub text `hub`'s `fit_options()` round the pins of `room`'s ship, once
## `HubShipMounts.draw_in` hung those. `screen` is the stations' look. The
## stations call it on every redraw, as they draw the mounts.
static func draw_in(room: HubRoom, hub: Object, screen: Dictionary) -> void:
	var mounts: HubShipMounts = HubShipMounts.of(room)
	if mounts == null or hub == null or not hub.has_method("fit_options"):
		return
	var drawn: HubFitFloat = of(room)
	if drawn == null:
		drawn = HubFitFloat.new(mounts, room.ship().ship_look().mounts(), screen, HubRoom.LAYER_BIT)
		mounts.add_child(drawn)
	var to_ship: Transform3D = HubScreenMeasure.in_space_of(mounts, room).affine_inverse()
	var eye: Vector3 = mounts.bay_eye if mounts.bay_eye != null else to_ship.origin
	drawn.show_options(hub.call("fit_options"), eye, to_ship.basis.get_scale().x)


func _init(mounts: HubShipMounts, look: Dictionary, screen: Dictionary, layers: int) -> void:
	name = NODE_NAME
	visible = false
	_mounts = mounts
	_look = look
	_screen = screen
	_layers = layers
	_ring = _torus(_mounts.kept_materials()[1])
	add_child(_ring)
	_name = HubScreenWords.label("Name", int(screen["open_title_font_size"]), layers, screen)
	add_child(_name)


## Shows `drawing` (`HubFitOptions.drawing`) round its slot's mark, seen from
## `eye`; `metre` is a room metre in the ship's space, which this hangs in.
func show_options(drawing: Dictionary, eye: Vector3, metre: float) -> void:
	spots.clear()
	selected = ""
	slot = str(drawing.get("slot", ""))
	visible = slot != "" and _mounts.marks.has(slot)
	_ring.visible = false
	_name.visible = false
	_kept.begin()
	var options: Array = drawing.get("options", []) if visible else []
	var pin: Vector3 = _mounts.marks[slot].position if visible else Vector3.ZERO
	for i: int in options.size():
		var option: Dictionary = options[i]
		var key: String = "%s|%s" % [drawing["kind"], option["item"]]
		var spot: Node3D = _kept.take(key)
		if spot == null:
			spot = _kept.keep(key, _make(str(drawing["kind"]), str(option["item"])))
			add_child(spot)
		spot.transform = place(i, options.size(), eye, pin, metre)
		spots[str(option["key"])] = spot
		if option["selected"]:
			_mark(spot, option, metre)
	_kept.end()


## Where choice `index` of `count` stands, its +z to the eye, in the space of
## `eye` and `pin`: `metre` of that space is one metre in the room.
static func place(index: int, count: int, eye: Vector3, pin: Vector3, metre: float) -> Transform3D:
	var to_pin: Vector3 = pin - eye
	var flat: Vector3 = Vector3(to_pin.x, 0.0, to_pin.z).normalized()
	var pitch: float = rad_to_deg(asin(clampf(to_pin.normalized().y, -1.0, 1.0)))
	@warning_ignore("integer_division")
	var row: int = index / COLUMNS
	var in_row: int = mini(COLUMNS, count - row * COLUMNS)
	var across: float = (float(index % COLUMNS) - float(in_row - 1) * 0.5) * STEP_DEG.x
	var above: float = float(ceili(float(count) / float(COLUMNS)) - 1) * STEP_DEG.y  # The first row over the last.
	var last: float = maxf(pitch + FIRST_DEG if pitch <= 0.0 else pitch - FIRST_DEG - above, LOWEST_DEG)
	var up: float = last + above - STEP_DEG.y * float(row)
	var turned: Basis = Basis.looking_at(flat) * Basis(Vector3.UP, deg_to_rad(-across)) * Basis(Vector3.RIGHT, deg_to_rad(up))
	var away: float = minf(AHEAD_M * metre, to_pin.length() - BEFORE_PIN_M * metre)
	return Transform3D(turned.scaled(Vector3.ONE * metre), eye + turned * Vector3.FORWARD * away)


## The key of the choice the ray from `origin` along `direction` (in the space of
## `room`) passes nearest, within `PICK_M`; "" for none.
func pick(origin: Vector3, direction: Vector3, room: Node) -> String:
	var points: Dictionary[String, Vector3] = {}
	for key: String in spots:
		points[key] = at(key, room)
	return HubStationAim.pick(origin, direction, points, PICK_M)


## The name under the selected choice, or "" while none shows.
func name_shown() -> String:
	return _name.text if _name.visible else ""


## Whether the aim can pick a choice now.
func can_point() -> bool:
	return is_visible_in_tree() and not spots.is_empty()


## Where choice `key` is, in the space of `room`.
func at(key: String, room: Node) -> Vector3:
	return HubScreenMeasure.in_space_of(spots[key], room).origin


## A choice's angle in degrees off the ray from `origin` along `direction` (in
## `room`'s space); INF for one not shown.
func miss_of(room: Node, origin: Vector3, direction: Vector3) -> Callable:
	return func(key: String) -> float:
		return rad_to_deg(direction.angle_to(at(key, room) - origin)) if spots.has(key) else INF


## Rings `spot`, the selected `option`'s, and names it.
func _mark(spot: Node3D, option: Dictionary, metre: float) -> void:
	selected = str(option["key"])
	_ring.visible = true
	_ring.transform = spot.transform * _facing(RING)
	HubScreenWords.put(_name, str(option["name"]), _screen["selected_color"])
	_name.transform = spot.transform * Transform3D(Basis.from_scale(Vector3.ONE * NAME_GROW), Vector3(0.0, -NAME_DROP_M, 0.0))


## A choice for `item` ("" for the ring that empties the slot) of mounts of
## `kind`, `SIZE_M` across.
func _make(kind: String, item: String) -> Node3D:
	var spot: Node3D = Node3D.new()
	spot.name = "Choice_%s" % (item if item != "" else HubFitOptions.EMPTY)
	if item == "":
		var empty: MeshInstance3D = _torus(_mounts.kept_materials()[0])
		empty.transform = _facing(EMPTY_RING)
		spot.add_child(empty)
		return spot
	var piece: MeshInstance3D = _mesh()
	spot.add_child(piece)
	var turn: Basis = Basis(Vector3.UP, deg_to_rad(TURN_DEG))
	if GUN_KINDS.has(kind) and _mounts.models.lay(piece, item, Vector3.ZERO, SIZE_M):
		piece.transform = Transform3D(turn, Vector3.ZERO) * piece.transform
		return spot
	var spec: Dictionary = ShipLookMounts.fitted_piece(_look, kind, 0, item)
	var size: Vector3 = spec["size"]
	piece.mesh = ShipModel.mesh_for(spec["shape"])
	piece.material_override = _mounts.material_of(kind, spec)
	var shaped: Basis = Basis.from_euler((spec["turn"] as Vector3) * (PI / 180.0)) \
		* Basis.from_scale(size * (SIZE_M * 0.5 / maxf(size.x, maxf(size.y, size.z))))  # Shapes are 2 across.
	piece.transform = Transform3D(turn * shaped, Vector3.ZERO)
	if GUN_KINDS.has(kind):
		WeaponSkin.lay(piece, Transform3D(shaped, Vector3.ZERO))
	return spot


## A flat ring `grow` times a choice's size, facing +z.
static func _facing(grow: float) -> Transform3D:
	var across: float = SIZE_M * 0.5 * grow
	return Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(across, across * RING_THICK, across)), Vector3.ZERO)


func _torus(material: Material) -> MeshInstance3D:
	var made: MeshInstance3D = _mesh()
	made.mesh = ShipModel.mesh_for("torus")
	made.material_override = material
	return made


func _mesh() -> MeshInstance3D:
	var made: MeshInstance3D = MeshInstance3D.new()
	made.layers = _layers
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made
