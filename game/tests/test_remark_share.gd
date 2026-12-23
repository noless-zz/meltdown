extends RefCounted

## The remark package is handed to WhatsApp, or else to the share sheet (#2902,
## DEV-7, DEV-10, PLT-1). A fake stands in for Java, so the real Android calls
## of `RemarkShareAndroid` run here.

const FILE: String = "user://test_remark_share/meltdown-remarks-x.zip"
const WHATSAPP: String = "startActivity com.whatsapp"
const SHEET: String = "startActivity chooser"
const NOT_FOUND: String = "android.content.ActivityNotFoundException: No Activity found"
const READ_AND_NEW_TASK: int = 0x10000001


static func _share(java: FakeJavaShare, throws: Dictionary = {}) -> RemarkShare:
	DirAccess.make_dir_recursive_absolute(FILE.get_base_dir())
	var file: FileAccess = FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string("zip")
	file.close()
	var android: FakeRemarkShareAndroid = FakeRemarkShareAndroid.new(java)
	android.throws = throws
	return RemarkShare.new(null, android)


static func _clean() -> void:
	DirAccess.remove_absolute(FILE)
	DirAccess.remove_absolute(FILE.get_base_dir())


## What is wrong with the `ACTION_SEND` intent, or "".
static func _wrong(intent: FakeJavaShare, java: FakeJavaShare) -> String:
	if intent.data["action"] != "android.intent.action.SEND" or intent.data["type"] != "application/zip":
		return "action %s, type %s" % [intent.data["action"], intent.data["type"]]
	if intent.data["flags"] != READ_AND_NEW_TASK:
		return "flags %x: no leave to read" % intent.data["flags"]
	var extras: Dictionary = intent.data["extras"]
	if extras.keys() != ["android.intent.extra.STREAM"]:
		return "extras %s" % [extras.keys()]
	var uri: FakeJavaShare = extras["android.intent.extra.STREAM"]
	if uri.kind != "uri" or uri.data != {"context": java.get_instance_id(),
			"authority": "io.example.meltdown.fileprovider", "path": ProjectSettings.globalize_path(FILE)}:
		return "the stream is %s %s" % [uri.kind, uri.data]
	return ""


func test_whatsapp_is_asked_first_with_the_file_and_leave_to_read_it() -> String:
	var java: FakeJavaShare = FakeJavaShare.new()
	var share: RemarkShare = _share(java)
	if not java.log.is_empty():
		return "Java was called before a press: %s" % [java.log]
	var took: bool = share.share(FILE)
	_clean()
	if not took or share.taken_by != "WhatsApp" or share.text != "Opened WhatsApp" or not share.refusals.is_empty():
		return "gave %s, '%s', '%s'" % [took, share.taken_by, share.text]
	if java.started.size() != 1 or java.started[0].data.get("package") != "com.whatsapp":
		return "started %s" % [java.log]
	return _wrong(java.started[0], java)


func test_without_whatsapp_the_share_sheet_gets_the_same_file() -> String:
	var java: FakeJavaShare = FakeJavaShare.new()
	var share: RemarkShare = _share(java, {WHATSAPP: NOT_FOUND})
	var took: bool = share.share(FILE)
	_clean()
	if not took or share.taken_by != "the share sheet" or share.text != "Opened the share sheet":
		return "gave %s, '%s', '%s'" % [took, share.taken_by, share.text]
	if share.refusals != PackedStringArray(["WhatsApp: startActivity threw " + NOT_FOUND]):
		return "WhatsApp's refusal reads %s" % [share.refusals]
	if java.started.size() != 2 or java.started[1].kind != "chooser":
		return "started %s" % [java.log]
	var chooser: Dictionary = java.started[1].data
	if chooser["title"] != "Share remarks" or chooser["flags"] != READ_AND_NEW_TASK:
		return "the sheet has title %s, flags %x" % [chooser["title"], chooser["flags"]]
	var inner: FakeJavaShare = chooser["intent"]
	if inner.data.has("package"):
		return "the sheet is still held to %s" % inner.data["package"]
	return _wrong(inner, java)


func test_both_failing_names_the_call_and_what_java_said() -> String:
	var java: FakeJavaShare = FakeJavaShare.new()
	var share: RemarkShare = _share(java, {WHATSAPP: NOT_FOUND, SHEET: "java.lang.SecurityException: no"})
	var took: bool = share.share(FILE)
	_clean()
	var wanted: String = "Not shared: WhatsApp: startActivity threw %s; " % NOT_FOUND \
			+ "the share sheet: startActivity threw java.lang.SecurityException: no"
	if took or share.taken_by != "" or share.text != wanted:
		return "gave %s, '%s', '%s'" % [took, share.taken_by, share.text]
	return ""


func test_every_java_call_that_throws_is_reported_under_its_own_name() -> String:
	var calls: Dictionary = {
		"getPackageName": "getPackageName", "File": "new File(", "getUriForFile": "FileProvider.getUriForFile",
		"Intent": "new Intent", "Bundle": "new Bundle", "putParcelable": "Bundle.putParcelable",
		"putExtras": "Intent.putExtras", "addFlags": "Intent.addFlags",
		"setAction": "Intent.setAction", "setType": "Intent.setType",
		"setPackage": "Intent.setPackage", "createChooser": "Intent.createChooser",
	}
	for call_name: String in calls:
		var java: FakeJavaShare = FakeJavaShare.new()
		var share: RemarkShare = _share(java, {call_name: "java.lang.Error: x", WHATSAPP: NOT_FOUND, SHEET: NOT_FOUND})
		var took: bool = share.share(FILE)
		_clean()
		if took or not share.text.contains(calls[call_name]) or not share.text.contains(" threw java.lang.Error: x"):
			return "%s throwing gave %s, '%s'" % [call_name, took, share.text]
	return ""


func test_a_class_that_cannot_be_wrapped_is_named_and_nothing_starts() -> String:
	for class_path: String in ["androidx.core.content.FileProvider", "java.io.File", "android.content.Intent",
			"android.os.Bundle"]:
		var java: FakeJavaShare = FakeJavaShare.new()
		var share: RemarkShare = _share(java)
		(share.android as FakeRemarkShareAndroid).unknown_classes = PackedStringArray([class_path])
		var took: bool = share.share(FILE)
		_clean()
		if took or not java.started.is_empty() or not share.text.contains("could not wrap " + class_path):
			return "without %s: %s, '%s'" % [class_path, took, share.text]
	return ""


func test_a_missing_file_starts_nothing() -> String:
	var java: FakeJavaShare = FakeJavaShare.new()
	var share: RemarkShare = _share(java)
	_clean()
	for path: String in [FILE, ""]:
		if share.share(path) or share.text != "Nothing to share: no file":
			return "'%s' gave '%s'" % [path, share.text]
	if not java.log.is_empty() or not (share.android as FakeRemarkShareAndroid).wrapped.is_empty():
		return "Java was called: %s" % [java.log]
	return ""


func test_a_second_press_forgets_the_first() -> String:
	var java: FakeJavaShare = FakeJavaShare.new()
	var share: RemarkShare = _share(java, {WHATSAPP: NOT_FOUND, SHEET: NOT_FOUND})
	share.share(FILE)
	(share.android as FakeRemarkShareAndroid).throws = {}
	var took: bool = share.share(FILE)
	_clean()
	if not took or not share.refusals.is_empty() or share.taken_by != "WhatsApp":
		return "the second press gave %s, %s" % [took, share.refusals]
	return ""


func test_off_android_it_says_so_and_wraps_nothing() -> String:
	if OS.get_name() == "Android":
		return ""
	_share(FakeJavaShare.new())
	var share: RemarkShare = RemarkShare.new()
	var took: bool = share.share(FILE)
	_clean()
	if share.android != null:
		return "an Android side was made on %s" % OS.get_name()
	if took or share.taken_by != "" or share.text != "Sharing works on the headset only":
		return "gave %s, '%s'" % [took, share.text]
	return ""


func test_sharing_uploads_nothing_and_touches_no_simulation() -> String:
	for path: String in ["res://xr/remark_share.gd", "res://xr/remark_share_android.gd",
			"res://xr/remark_share_rules.gd"]:
		var source: String = FileAccess.get_file_as_string(path)
		for word: String in ["Sim.", "Simulation", "LocalSession", "ShipState", "HTTPRequest", "HTTPClient",
				"StreamPeerTCP", "TCPServer", "OS.shell"]:
			if source.contains(word):
				return "%s uses %s" % [path.get_file(), word]
	return ""
