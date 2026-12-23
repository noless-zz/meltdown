class_name FakeJavaShare
extends RefCounted

## Stands in for every Java class and object `RemarkShareAndroid` touches
## (#2902): the activity, `File`, `FileProvider`, `Intent` and `Bundle`. Each
## object is one of these with its own `kind`; all of them write their calls to
## the one `log` of the activity, with the values that matter to the tests.

const ACTION_SEND: String = "android.intent.action.SEND"
const EXTRA_STREAM: String = "android.intent.extra.STREAM"
const FLAG_GRANT_READ_URI_PERMISSION: int = 1
const FLAG_ACTIVITY_NEW_TASK: int = 0x10000000

var kind: String = ""
var package: String = "io.example.meltdown"
var log: PackedStringArray = PackedStringArray()
## Intents given to `startActivity`, in order.
var started: Array[FakeJavaShare] = []
## What was put into an intent, a bundle, a file or a URI.
var data: Dictionary = {}

var _home: WeakRef = null


func _init(p_kind: String = "activity", home: FakeJavaShare = null) -> void:
	kind = p_kind
	_home = weakref(home if home != null else self)


## Godot does not give script constants to `Object.get`; Java's are read so.
func _get(property: StringName) -> Variant:
	return get_script().get_script_constant_map().get(property)


func getPackageName() -> String:
	_note("getPackageName")
	return package


func startActivity(intent: FakeJavaShare) -> void:
	started.append(intent)
	_note("startActivity %s" % intent.data.get("package", intent.kind))


func File(path: String) -> FakeJavaShare:
	return _made("file", "File", {"path": path})


func getUriForFile(context: Object, authority: String, file: FakeJavaShare) -> FakeJavaShare:
	return _made("uri", "getUriForFile", {"context": context.get_instance_id(), "authority": authority,
			"path": file.data["path"]})


func Intent() -> FakeJavaShare:
	return _made("intent", "Intent", {"flags": 0})


func Bundle() -> FakeJavaShare:
	return _made("bundle", "Bundle", {})


func createChooser(intent: FakeJavaShare, title: String) -> FakeJavaShare:
	return _made("chooser", "createChooser", {"intent": intent, "title": title, "flags": 0})


func setAction(action: String) -> void:
	data["action"] = action
	_note("setAction")


func setType(mime_type: String) -> void:
	data["type"] = mime_type
	_note("setType")


func setPackage(name: String) -> void:
	data["package"] = name
	_note("setPackage")


func addFlags(flags: int) -> void:
	data["flags"] = int(data["flags"]) | flags
	_note("addFlags")


func putParcelable(key: String, value: FakeJavaShare) -> void:
	data[key] = value
	_note("putParcelable")


func putExtras(extras: FakeJavaShare) -> void:
	data["extras"] = extras.data
	_note("putExtras")


func _made(p_kind: String, call_name: String, values: Dictionary) -> FakeJavaShare:
	var home: FakeJavaShare = _home.get_ref()
	var made: FakeJavaShare = FakeJavaShare.new(p_kind, home)
	made.data = values
	_note(call_name)
	return made


func _note(call_name: String) -> void:
	(_home.get_ref() as FakeJavaShare).log.append(call_name)
