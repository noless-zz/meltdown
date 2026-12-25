class_name LogCapture
extends Logger

## Collects what is printed between `start` and `stop`, for tests of a log line
## a report depends on. Godot may call a logger from any thread, hence the mutex.

var _mutex: Mutex = Mutex.new()
var _lines: PackedStringArray = PackedStringArray()


func start() -> void:
	OS.add_logger(self)


## Ends the capture and returns the printed lines that hold `part`.
func stop(part: String) -> PackedStringArray:
	OS.remove_logger(self)
	var found: PackedStringArray = PackedStringArray()
	_mutex.lock()
	for line: String in _lines:
		if line.contains(part):
			found.append(line.strip_edges())
	_mutex.unlock()
	return found


func _log_message(message: String, _error: bool) -> void:
	_mutex.lock()
	_lines.append(message)
	_mutex.unlock()
