class_name ServerOptions
extends RefCounted

## The dedicated server's command-line options (MP-3, #2292), read from the
## user arguments after `--`:
##
##   meltdown.x86_64 --headless -- --host --port 24750 --seed 7 --players 2
##
## `--host` asks for the server; the others are optional and may be written
## `--port 24750` or `--port=24750`. Anything else after `--` is refused, so a
## typo never starts a server on values nobody asked for. Pure parsing: no
## socket, file or node.

const HOST: String = "--host"
const DEFAULT_PORT: int = 24750
const DEFAULT_SEED: int = 1
const DEFAULT_PLAYERS: int = 2
## MP-1: one to four players share a run.
const MAX_PLAYERS: int = 4
const MAX_PORT: int = 65535
const _VALUED: Array[String] = ["--port", "--seed", "--players"]

var port: int = DEFAULT_PORT
var level_seed: int = DEFAULT_SEED
var players: int = DEFAULT_PLAYERS
## Why the options were refused, in one line; empty when they were read.
var error: String = ""


## True when `args` ask for the dedicated server.
static func requested(args: PackedStringArray) -> bool:
	return args.has(HOST)


## Reads `args`, the user arguments. Check `error` before using the values.
static func parse(args: PackedStringArray) -> ServerOptions:
	var options: ServerOptions = ServerOptions.new()
	var seen: Dictionary[String, bool] = {}
	var index: int = 0
	while index < args.size() and options.error.is_empty():
		var word: String = args[index]
		index += 1
		var name: String = word.get_slice("=", 0)
		if seen.has(name):
			options.error = "%s is given twice" % name
		elif name == HOST and word == HOST:
			seen[name] = true
		elif _VALUED.has(name):
			seen[name] = true
			var value: String = ""
			if word.contains("="):
				value = word.substr(name.length() + 1)
			elif index < args.size():
				value = args[index]
				index += 1
			options._take(name, value)
		else:
			options.error = "unknown option %s (the server takes --host, --port, --seed and --players)" % word
	if options.error.is_empty() and not seen.has(HOST):
		options.error = "--host is missing"
	return options


func _take(name: String, value: String) -> void:
	if not value.is_valid_int():
		error = "%s needs a whole number, not \"%s\"" % [name, value]
		return
	var number: int = value.to_int()
	match name:
		"--port":
			if number < 1 or number > MAX_PORT:
				error = "--port must be from 1 to %d, not %d" % [MAX_PORT, number]
			port = number
		"--seed":
			if number < 0:
				error = "--seed must not be negative, not %d" % number
			level_seed = number
		"--players":
			if number < 1 or number > MAX_PLAYERS:
				error = "--players must be from 1 to %d, not %d" % [MAX_PLAYERS, number]
			players = number
