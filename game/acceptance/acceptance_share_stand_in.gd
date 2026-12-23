class_name AcceptanceShareStandIn
extends RemarkShareAndroid

## Stands where the Android calls of `RemarkShare` are during a device run
## (#2904, DEV-6): it notes what it is handed and opens nothing, so a step can
## press the Remarks page's WhatsApp row without another app coming up.

## Every file handed over, as `prepare` got it.
var prepared: PackedStringArray = PackedStringArray()
## The apps asked to take the file, in order.
var asked: PackedStringArray = PackedStringArray()
## The last file's bytes at the hand-over.
var bytes: PackedByteArray = PackedByteArray()
## False makes every app, and the share sheet, refuse.
var takes: bool = true


func _init() -> void:
	super(null)


func prepare(target: String) -> bool:
	prepared.append(target)
	bytes = FileAccess.get_file_as_bytes(target)
	return true


func send_to(package: String, _mime_type: String) -> bool:
	return _ask(package)


func send_by_sheet(_mime_type: String, title: String) -> bool:
	return _ask(title)


func _ask(app: String) -> bool:
	asked.append(app)
	failure = "" if takes else "no such app"
	return takes
