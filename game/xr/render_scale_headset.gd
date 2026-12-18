class_name RenderScaleHeadset
extends RefCounted

## What the headset calls itself (#2655, PLT-3), for `RenderScaleTable` to pick
## its row by. Two names, because neither is certain alone: Android's
## `Build.MODEL` ("Quest 3" on the owner's headset), which Meta advises against
## relying on, and `Build.DEVICE`, the code name ("panther" on a Quest 3S),
## which no Meta page documents but other Quest software tells the models
## apart by. Both are known before the OpenXR session starts.

const BUILD_CLASS: String = "android.os.Build"

static var _reported: PackedStringArray = PackedStringArray()


## The model name first, then the code name where there is one.
static func reported_names() -> PackedStringArray:
	if _reported.is_empty():
		_reported.append(OS.get_model_name())
		var code_name: String = _code_name()
		if code_name != "":
			_reported.append(code_name)
	return _reported


static func _code_name() -> String:
	if OS.get_name() != "Android":
		return ""
	var build: JavaClass = JavaClassWrapper.wrap(BUILD_CLASS)
	var value: Variant = build.get("DEVICE") if build != null else null
	return str(value) if value != null else ""
