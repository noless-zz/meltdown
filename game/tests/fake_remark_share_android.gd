class_name FakeRemarkShareAndroid
extends RemarkShareAndroid

## The real `RemarkShareAndroid` with `FakeJavaShare` in place of Java, so its
## own calls run off Android (#2902).

## The exception's text by the call that throws it, as `FakeJavaShare` logs it.
var throws: Dictionary = {}
## Classes that cannot be wrapped.
var unknown_classes: PackedStringArray = PackedStringArray()
var wrapped: PackedStringArray = PackedStringArray()

var _seen: int = 0


func _init(fake: FakeJavaShare) -> void:
	super(fake)


func wrap_class(class_path: String) -> Object:
	wrapped.append(class_path)
	if unknown_classes.has(class_path):
		failure = "could not wrap %s" % class_path
		return null
	return FakeJavaShare.new(class_path, activity as FakeJavaShare)


## Any call since the last look that throws: one not looked at in time is then
## reported under a later call's name, and the test of that call fails.
func pending_exception() -> Object:
	var log: PackedStringArray = (activity as FakeJavaShare).log
	while _seen < log.size():
		_seen += 1
		if throws.has(log[_seen - 1]):
			return FakeJavaException.new(throws[log[_seen - 1]])
	return null
