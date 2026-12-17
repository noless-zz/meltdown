extends RefCounted

## Which gun the pop-up means (#2547, SLV-1, LOT-4, ARC-3): with two guns in
## range exactly one wears the mark, the one the pop-up names; flying nearer
## the other moves it; the ring and the plate's frame share one colour; and
## the line starts at the plate's edge.

const NEAR: String = "needle_gun"
const FAR: String = "pulse_cannon"


static func _part_of(id: String) -> WeaponDef:
	var weapon: WeaponDef = WeaponDef.new()
	weapon.name = id.capitalize()
	weapon.damage = 8.0 if id == NEAR else 12.0
	return weapon


static func _ship_at(at: Vector3) -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.position = at
	return ship


## The view under a cockpit frame, the frame at `frame_at` with no turn.
static func _view(compare: DropCompare) -> DropCompareView:
	var frame: Node3D = Node3D.new()
	return DropCompareView.feed(frame, compare)


## Where `view` draws the drop at session point `point`, with the frame at `frame_at`.
static func _expected(view: DropCompareView, frame_at: Vector3, point: Vector3) -> Vector3:
	return view.transform.affine_inverse() * (point - frame_at)


static func _shown(view: DropCompareView, compare: DropCompare, frame_at: Vector3) -> void:
	view.show_compare(compare)
	view.show_mark(compare, Transform3D(Basis.IDENTITY, -frame_at))


func test_two_guns_in_range_one_mark_on_the_named_gun_and_it_moves() -> String:
	var compare: DropCompare = DropCompare.new(DropCompareLook.load_file())
	var a: Vector3 = Vector3(-3.0, 0.0, -6.0)
	var b: Vector3 = Vector3(4.0, 1.0, -9.0)
	var guns: Array[SalvageItem] = [SalvageItem.new(NEAR, a), SalvageItem.new(FAR, b)]
	var at: Vector3 = Vector3.ZERO
	var ship: ShipState = _ship_at(at)
	compare.update(ship, guns, _part_of, 1)
	var view: DropCompareView = _view(compare)
	_shown(view, compare, at)
	var marks: int = 0
	for child: Node in view.get_children():
		if child is DropCompareMark:
			marks += 1
	if marks != 1:
		return "%d marks under the pop-up, wanted exactly one" % marks
	if compare.title != "Needle Gun" or not view.mark.visible:
		return "the pop-up names %s, mark shown %s" % [compare.title, view.mark.visible]
	if not view.mark.target.is_equal_approx(_expected(view, at, a)):
		return "the mark is at %s, the named gun at %s" % [view.mark.target, _expected(view, at, a)]
	# Nearer the other gun: the pop-up and the mark both move to it.
	at = Vector3(3.0, 1.0, -7.0)
	ship.position = at
	compare.update(ship, guns, _part_of, 2)
	_shown(view, compare, at)
	if compare.title != "Pulse Cannon":
		return "nearer the cannon the pop-up names %s" % compare.title
	if not view.mark.target.is_equal_approx(_expected(view, at, b)):
		return "the mark stayed at %s, the cannon is at %s" % [view.mark.target, _expected(view, at, b)]
	if view.mark.target.is_equal_approx(_expected(view, at, a)):
		return "the needle gun still wears the mark"
	view.get_parent().free()
	return ""


func test_the_line_starts_at_the_plate_edge_nearer_the_gun() -> String:
	var compare: DropCompare = DropCompare.new(DropCompareLook.load_file())
	for x: float in [-6.0, 6.0]:
		compare.update(_ship_at(Vector3.ZERO), [SalvageItem.new(NEAR, Vector3(x, 0.0, -6.0))] as Array[SalvageItem],
			_part_of, 1)
		var view: DropCompareView = _view(compare)
		_shown(view, compare, Vector3.ZERO)
		var edge: float = view.plate_size.x * 0.5
		if not is_equal_approx(absf(view.mark.start.x), edge) or signf(view.mark.start.x) != signf(view.mark.target.x):
			return "for a gun at x %s the line starts at %s, plate half width %s" % [x, view.mark.start, edge]
		var line_middle: Vector3 = view.mark.line.position
		if not line_middle.is_equal_approx((view.mark.start + view.mark.target) * 0.5):
			return "the line's middle %s is not between the edge and the gun" % line_middle
		view.get_parent().free()
	return ""


func test_the_ring_and_the_frame_share_the_frame_colour() -> String:
	var look: DropCompareLook = DropCompareLook.load_file()
	var compare: DropCompare = DropCompare.new(look)
	compare.update(_ship_at(Vector3.ZERO), [SalvageItem.new(NEAR, Vector3(0.0, 0.0, -5.0))] as Array[SalvageItem],
		_part_of, 1)
	var view: DropCompareView = _view(compare)
	var want: Color = look.colors["frame_color"]
	var ring: StandardMaterial3D = view.mark.ring.material_override as StandardMaterial3D
	if ring == null or ring.albedo_color != want:
		return "the ring is not in the frame colour %s" % want
	var bars: int = 0
	for node: Node in view.find_children("Frame*", "MeshInstance3D", true, false):
		var material: StandardMaterial3D = (node as MeshInstance3D).material_override as StandardMaterial3D
		if material == null or material.albedo_color != want:
			return "frame bar %s is not in the frame colour" % node.name
		bars += 1
	view.get_parent().free()
	return "" if bars == 4 else "the plate has %d frame bars, wanted 4" % bars


func test_no_mark_while_closed_held_or_without_a_world() -> String:
	var compare: DropCompare = DropCompare.new(DropCompareLook.load_file())
	var ship: ShipState = _ship_at(Vector3.ZERO)
	var view: DropCompareView = _view(compare)
	_shown(view, compare, Vector3.ZERO)
	if view.mark.visible:
		return "marked a gun while closed"
	compare.update(ship, [SalvageItem.new(NEAR, Vector3(0, 0, -2))] as Array[SalvageItem], _part_of, 1)
	DropCompareView.feed(view.get_parent() as Node3D, compare)
	if view.mark.visible:
		return "marked a gun with no world to place it in"
	compare.update(ship, [] as Array[SalvageItem], _part_of, 2)
	_shown(view, compare, Vector3.ZERO)
	if not compare.is_open or view.mark.visible:
		return "after the take: open %s, mark shown %s" % [compare.is_open, view.mark.visible]
	view.get_parent().free()
	return ""
