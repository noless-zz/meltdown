class_name RemarkSendLog
extends RefCounted

## What "Send to phone" writes to the game's log (#2903, part 3 of #2888, DEV-7):
## one line, all with the same prefix, for the start, each connection's answer,
## each download finished or broken off, each gap in the polls and the stop with
## its reason. The owner's "it didn't work" can then be read from the log:
## whether the phone ever reached the headset, and what it got.
##
## It counts the lines by kind for the page, the tests and the acceptance step.
## A phone's address is never written.

const PREFIX: String = "Meltdown: send to phone: "
const START: String = "start"
const NOT_STARTED: String = "not_started"
## A connection's answer.
const FILE: String = "file"
const NOT_FOUND: String = "not_found"
const REFUSED: String = "refused"
const NO_REQUEST: String = "no_request"
## How a download ended.
const FINISHED: String = "finished"
const BROKEN: String = "broken"
const GAP: String = "gap"
const STOP: String = "stop"
const ANSWERS: Dictionary[String, String] = {
	FILE: "the file",
	NOT_FOUND: "not found",
	REFUSED: "refused, not on the local network",
	NO_REQUEST: "closed with no request",
}

## The lines since the last `clear`, oldest first.
var lines: Array[String] = []
## How many lines of each kind since the last `clear`; a kind not seen is absent.
var counts: Dictionary[String, int] = {}


func clear() -> void:
	lines.clear()
	counts.clear()


func count(kind: String) -> int:
	return counts.get(kind, 0)


func started(address: String, bytes: int) -> void:
	_write(START, "started at %s, %d bytes" % [address, bytes])


func not_started(reason: String) -> void:
	_write(NOT_STARTED, "not started: %s" % reason)


## One connection and its answer, a key of `ANSWERS`.
func connection(answer: String) -> void:
	_write(answer, "connection: %s" % ANSWERS[answer])


## A download that ended after `handed` of the file's `bytes` were handed over.
func download(handed: int, bytes: int) -> void:
	var whole: bool = handed >= bytes
	_write(FINISHED if whole else BROKEN,
		"download %s: %d of %d bytes" % ["finished" if whole else "broken off", handed, bytes])


func gap(seconds: float) -> void:
	_write(GAP, "nothing answered for %.1f s: the headset was probably asleep" % seconds)


func stopped(reason: String) -> void:
	_write(STOP, "stopped: %s" % reason)


func _write(kind: String, text: String) -> void:
	counts[kind] = count(kind) + 1
	lines.append(PREFIX + text)
	print(lines[-1])
