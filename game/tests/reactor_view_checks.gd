extends RefCounted

## Shared constants and the valid-look helper for `test_reactor_view.gd`. They
## live in a base script so the test file stays well under the 300-line limit
## (issue #2191) without splitting its cases: the test file extends this one,
## so every name still answers through it.

const SCRIPT_PATHS: Array[String] = ["res://view/reactor_view.gd", "res://view/reactor_look.gd",
	"res://view/reactor_machine.gd", "res://view/reactor_machine_look.gd", "res://view/reactor_flames.gd"]
const OUTSIDE_DIRS: Array[String] = ["res://xr", "res://meta", "res://net"]
const SCRATCH_DIR: String = "user://test_reactor_view"
const EPSILON: float = 1e-4


func _valid_look() -> Dictionary:
	var data: Dictionary = {}
	for key: String in ReactorLook.FALLBACK:
		var value: Variant = ReactorLook.FALLBACK[key]
		if value is Color:
			var color: Color = value
			data[key] = [color.r, color.g, color.b]
		else:
			data[key] = value
	return data
