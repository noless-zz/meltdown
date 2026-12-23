class_name RemarkShareAndroid
extends RefCounted

## The Android calls that hand one file to another app (#2902, part 2 of #2888,
## DEV-7, PLT-1), through `JavaClassWrapper` only, so no plugin is needed. The
## content URI is built as `AndroidInstaller` builds it, which worked on the
## Quest 3 (#595); `xr/` may not depend on `meta/`, so the pattern is repeated
## here. The hand-over itself is an `ACTION_SEND` intent.
##
## `for_this_device` is the only way the game makes one: wrapping Java classes
## off Android fails. The tests put fakes behind `wrap_class` and
## `pending_exception`.

const PROVIDER_SUFFIX: String = ".fileprovider"

var activity: Object = null
## Why the last step failed: the call's name and the Java exception's own text
## when one was thrown. Read only after a step reported failure.
var failure: String = ""

var _uri: Object = null


func _init(p_activity: Object) -> void:
	activity = p_activity


## The Android side of this device, or null off Android.
static func for_this_device() -> RemarkShareAndroid:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return null
	return RemarkShareAndroid.new(Engine.get_singleton("AndroidRuntime").call("getActivity"))


## Builds the content URI for the file at the absolute path `target` and keeps
## it for the two `send` calls.
func prepare(target: String) -> bool:
	failure = ""
	_uri = null
	if activity == null:
		return _fail("no Android activity")
	var package: Variant = activity.call("getPackageName")
	if threw("getPackageName"):
		return false
	if package == null or str(package) == "":
		return _fail("getPackageName gave nothing")
	var provider_class: Object = wrap_class("androidx.core.content.FileProvider")
	var file_class: Object = wrap_class("java.io.File")
	if provider_class == null or file_class == null:
		return false
	var file: Object = file_class.call("File", target)
	if threw("new File('%s')" % target):
		return false
	# The Godot Android template declares this FileProvider, serving the game's
	# files directory and nothing else.
	var uri: Object = provider_class.call("getUriForFile", activity, str(package) + PROVIDER_SUFFIX, file)
	if threw("FileProvider.getUriForFile"):
		return false
	if uri == null:
		return _fail("FileProvider gave no URI for '%s'" % target)
	_uri = uri
	return true


## Offers the prepared file to the app `package` alone.
func send_to(package: String, mime_type: String) -> bool:
	var intent: Object = _send_intent(mime_type)
	if intent == null:
		return false
	intent.call("setPackage", package)
	if threw("Intent.setPackage"):
		return false
	return _start(intent)


## Offers the prepared file on the system share sheet, titled `title`.
func send_by_sheet(mime_type: String, title: String) -> bool:
	var intent: Object = _send_intent(mime_type)
	if intent == null:
		return false
	var intent_class: Object = wrap_class("android.content.Intent")
	if intent_class == null:
		return false
	var chooser: Object = intent_class.call("createChooser", intent, title)
	if threw("Intent.createChooser"):
		return false
	if chooser == null:
		return _fail("Intent.createChooser gave nothing")
	chooser.call("addFlags", _flags(intent_class))
	if threw("Intent.addFlags"):
		return false
	return _start(chooser)


## A new `ACTION_SEND` intent carrying the prepared URI, or null.
func _send_intent(mime_type: String) -> Object:
	failure = ""
	if _uri == null:
		failure = "no content URI built"
		return null
	var intent_class: Object = wrap_class("android.content.Intent")
	var bundle_class: Object = wrap_class("android.os.Bundle")
	if intent_class == null or bundle_class == null:
		return null
	var intent: Object = intent_class.call("Intent")
	if threw("new Intent"):
		return null
	var extras: Object = bundle_class.call("Bundle")
	if threw("new Bundle"):
		return null
	if intent == null or extras == null:
		failure = "no intent or bundle was made"
		return null
	intent.call("setAction", intent_class.get("ACTION_SEND"))
	if threw("Intent.setAction"):
		return null
	intent.call("setType", mime_type)
	if threw("Intent.setType"):
		return null
	# A bundle, because `Intent.putExtra` has an overload for nearly every type
	# and the wrapper takes the first that fits; `putParcelable` has one.
	extras.call("putParcelable", intent_class.get("EXTRA_STREAM"), _uri)
	if threw("Bundle.putParcelable"):
		return null
	intent.call("putExtras", extras)
	if threw("Intent.putExtras"):
		return null
	intent.call("addFlags", _flags(intent_class))
	if threw("Intent.addFlags"):
		return null
	return intent


## Leave to read this one URI, for the app that takes it, in a task of its own.
static func _flags(intent_class: Object) -> int:
	return int(intent_class.get("FLAG_GRANT_READ_URI_PERMISSION")) | int(intent_class.get("FLAG_ACTIVITY_NEW_TASK"))


func _start(intent: Object) -> bool:
	activity.call("startActivity", intent)
	return not threw("startActivity")


func _fail(why: String) -> bool:
	failure = why
	return false


## The Java class `class_path`, or null with `failure` naming it. Its own method
## so the tests can stand in for Java.
func wrap_class(class_path: String) -> Object:
	var wrapped: Object = JavaClassWrapper.wrap(class_path)
	if wrapped == null:
		failure = "could not wrap %s" % class_path
	return wrapped


## Whether the last Java call threw; when it did, `failure` names the call and
## the exception's own text, so the pilot can read out exactly what Java said.
func threw(call_name: String) -> bool:
	var exception: Object = pending_exception()
	if exception == null:
		return false
	failure = "%s threw %s" % [call_name, str(exception.call("toString"))]
	return true


## The exception the last Java call left, or null.
func pending_exception() -> Object:
	return JavaClassWrapper.get_exception()
