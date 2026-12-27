extends RefCounted

## What the dialog over a pin draws beside each number it compares (#3089,
## CRF-4, CRW-2, GFX-2: "each marked better or worse by a shape and a colour").
## It reads the marks that show and the words' own colour, never the dialog's
## account of them (`HubFitDialogLay.marked`): a better, a worse and an unchanged
## number each look as `DropCompareLook` has them, and nothing of one comparison
## is left in the next, as every word and mark is used again. Which numbers are
## better is `test_hub_fit_compare.gd`'s.

const BETTER: String = "better"
const WORSE: String = "worse"
const NONE: String = "none"
const LOOKS: Dictionary[int, String] = {1: BETTER, -1: WORSE, 0: NONE}


static func _lay() -> HubFitDialogLay:
	return HubFitDialogLay.new(HubScreenLook.load_file(), HubRoom.LAYER_BIT)


## Lays a comparison with one row for each of `turns` (1 better, -1 worse, 0 unchanged).
static func _compare(lay: HubFitDialogLay, turns: Array[int]) -> void:
	var rows: Array[Dictionary] = []
	for i: int in turns.size():
		rows.append({"label": "Number %d" % i, "now": "10", "next": "12 (+2)" if turns[i] != 0 else "10", "better": turns[i]})
	lay.show_drawing({"title": "Primary 1", "now": "Pulse", "next": "Needle", "rows": rows, "cues": "A: use"}, "")


## Every mark that shows on `lay`.
static func _marks(lay: HubFitDialogLay) -> Array[HubIcon]:
	var out: Array[HubIcon] = []
	for each: Node in lay.find_children("*", "Node3D", true, false):
		var mark: HubIcon = each as HubIcon
		if mark != null and mark.visible and (mark.get_parent() as Node3D).visible:
			out.append(mark)
	return out


## Whether `mark` is drawn as `icon`: the same parts, turned and coloured the same.
static func _is_drawn_as(mark: HubIcon, icon: Dictionary) -> bool:
	var wanted: HubIcon = HubIcon.new(icon, mark.size_m)
	var same: bool = mark.part_count() == wanted.part_count() and mark.part_colors() == wanted.part_colors()
	for i: int in wanted.part_count() if same else 0:
		var drawn: MeshInstance3D = mark.get_child(i) as MeshInstance3D
		var asked: MeshInstance3D = wanted.get_child(i) as MeshInstance3D
		same = same and drawn.mesh == asked.mesh and drawn.transform.is_equal_approx(asked.transform)
	wanted.free()
	return same


## What stands beside number `row` on `lay`: `BETTER`, `WORSE`, `NONE`, or what
## is wrong with it.
static func _beside(lay: HubFitDialogLay, row: int) -> String:
	var look: DropCompareLook = DropCompareLook.load_file()
	var value: Label3D = lay.find_child("Next%d" % row, true, false) as Label3D
	var line: float = HubCardWords.line_m(HubScreenLook.load_file(), value.font_size)
	var found: String = NONE
	for mark: HubIcon in _marks(lay):
		if mark.position.y > value.position.y or mark.position.y < value.position.y - line:
			continue
		if found != NONE:
			return "two marks"
		if mark.position.x >= value.position.x:
			return "a mark behind the value"
		found = BETTER if _is_drawn_as(mark, look.icons["better_mark"]) else \
			WORSE if _is_drawn_as(mark, look.icons["worse_mark"]) else "a mark of neither look"
	return found


## What is wrong with how `lay` draws `turns`, or "".
static func _wrong(lay: HubFitDialogLay, turns: Array[int]) -> String:
	var look: DropCompareLook = DropCompareLook.load_file()
	var colors: Dictionary[int, Color] = {1: look.colors["better_color"], -1: look.colors["worse_color"],
		0: HubScreenLook.load_file()["text_color"]}
	for i: int in turns.size():
		var beside: String = _beside(lay, i)
		if beside != LOOKS[turns[i]]:
			return "number %d of %s has %s beside it" % [i, turns, beside]
		var value: Label3D = lay.find_child("Next%d" % i, true, false) as Label3D
		if not value.visible or not value.modulate.is_equal_approx(colors[turns[i]]):
			return "number %d of %s is written in %s, not %s (shown: %s)" % [i, turns, value.modulate, colors[turns[i]], value.visible]
	var marks: int = turns.size() - turns.count(0)
	if _marks(lay).size() != marks:
		return "%s shows %d marks" % [turns, _marks(lay).size()]
	return ""


func test_better_worse_and_unchanged_look_different() -> String:
	var look: DropCompareLook = DropCompareLook.load_file()
	var text: Color = HubScreenLook.load_file()["text_color"]
	if look.colors["better_color"].is_equal_approx(look.colors["worse_color"]) or look.colors["better_color"].is_equal_approx(text) \
			or look.colors["worse_color"].is_equal_approx(text):
		return "two of better %s, worse %s and unchanged %s are one colour" % [look.colors["better_color"],
			look.colors["worse_color"], text]
	var mark: HubIcon = HubIcon.new(look.icons["better_mark"], HubFitDialogLay.MARK_M)
	var same: bool = _is_drawn_as(mark, look.icons["worse_mark"])
	mark.free()
	return "better and worse wear one mark" if same else ""


func test_each_number_is_drawn_better_worse_or_unchanged() -> String:
	var lay: HubFitDialogLay = _lay()
	var result: String = ""
	for turns: Array[int] in [[1, -1, 0] as Array[int], [-1, 0, 1] as Array[int], [0, 1, -1, 1, -1] as Array[int]]:
		_compare(lay, turns)
		if result == "":
			result = _wrong(lay, turns)
	lay.free()
	return result


## The words and marks are used again: what the last comparison showed is gone.
func test_nothing_is_left_of_the_comparison_before() -> String:
	var lay: HubFitDialogLay = _lay()
	var result: String = ""
	for turns: Array[int] in [[1, -1, 1, -1] as Array[int], [-1, 1] as Array[int], [0, 0, 0, 0] as Array[int], [1] as Array[int]]:
		_compare(lay, turns)
		if result == "":
			result = _wrong(lay, turns)
	lay.show_drawing({"title": "Primary 1", "now": "Pulse", "note": "Damage 10", "cues": "B: back"}, "")
	if result == "" and not _marks(lay).is_empty():
		result = "with nothing compared %d marks show" % _marks(lay).size()
	lay.free()
	return result
