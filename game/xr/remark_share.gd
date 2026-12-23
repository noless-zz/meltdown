class_name RemarkShare
extends RefCounted

## Hands one file, the remark package, to WhatsApp or else to the system share
## sheet (#2902, part 2 of #2888, DEV-7). The other app then asks the pilot whom
## to send it to; the game itself uploads nothing and holds no account (DEV-10).
##
## Nothing happens until `share` is called, which is for a press on the Remarks
## page. Only the file it is given is offered. Which apps, the file's type and
## the texts are `RemarkShareRules`; the Java calls are `RemarkShareAndroid`,
## null off Android, where `share` only says so. "Opened" means Android started
## the app: whether the app then took the file, only the pilot can see. It knows
## nothing of the simulation (ARC-3).

const UNKNOWN_FAILURE: String = "no reason given"

var rules: RemarkShareRules
var android: RemarkShareAndroid
## What to tell the pilot after the last `share`.
var text: String = ""
## The name of what took the file at the last `share`, or "".
var taken_by: String = ""
## Why each one tried at the last `share` did not take the file, in order. It
## can hold WhatsApp's refusal although the share sheet then took the file.
var refusals: PackedStringArray = PackedStringArray()


func _init(p_rules: RemarkShareRules = null, p_android: RemarkShareAndroid = null) -> void:
	rules = p_rules if p_rules != null else RemarkShareRules.new()
	android = p_android if p_android != null else RemarkShareAndroid.for_this_device()


## Offers the file at `path` to each app in turn, then to the share sheet.
## Returns whether one was opened; `text` says which, or why none was.
func share(path: String) -> bool:
	taken_by = ""
	refusals = PackedStringArray()
	if android == null:
		text = rules.text("not_android_text")
		return false
	if path == "" or not FileAccess.file_exists(path):
		text = rules.text("no_file_text")
		return false
	if not android.prepare(ProjectSettings.globalize_path(path)):
		return _not_shared(_why())
	var mime_type: String = rules.text("mime_type")
	for app: Dictionary in rules.apps():
		if android.send_to(app["package"], mime_type):
			return _opened(app["name"])
		_refused(app["name"])
	if android.send_by_sheet(mime_type, rules.text("sheet_title_text")):
		return _opened(rules.text("sheet_name"))
	_refused(rules.text("sheet_name"))
	return _not_shared("; ".join(refusals))


func _opened(app: String) -> bool:
	taken_by = app
	text = rules.text("opened_text").replace("{app}", app)
	return true


func _refused(app: String) -> void:
	refusals.append("%s: %s" % [app, _why()])
	# In the log too: when the share sheet takes over, the page does not show it.
	print("Meltdown: remark sharing: ", refusals[-1])


func _not_shared(reason: String) -> bool:
	text = rules.text("failed_text").replace("{reason}", reason)
	return false


func _why() -> String:
	return android.failure if android.failure != "" else UNKNOWN_FAILURE
