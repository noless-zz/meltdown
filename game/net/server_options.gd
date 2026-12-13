class_name ServerOptions
extends RefCounted

## The dedicated server's command-line options (MP-3, MP-4), read from the
## user arguments after `--`. Two modes, one per launch:
##
##   meltdown-server.x86_64 --headless -- --host --port 24750 --seed 7 --players 2
##   meltdown-server.x86_64 --headless -- --rooms --port 24760 --max-rooms 50
##
## `--host` hosts one run (#2292); `--rooms` answers room codes (#2294). Values
## may be written `--port 24750` or `--port=24750`. Anything else after `--`,
## or an option of the other mode, is refused, so a typo never starts a server
## on values nobody asked for. Pure parsing: no socket, file or node.

const HOST: String = "--host"
const ROOMS: String = "--rooms"
const DEFAULT_PORT: int = 24750
const DEFAULT_ROOMS_PORT: int = 24760
const DEFAULT_SEED: int = 1
const DEFAULT_PLAYERS: int = 2
## MP-1: one to four players share a run.
const MAX_PLAYERS: int = 4
const MAX_PORT: int = 65535
## A room's host holds one connection, so this also bounds the server's peers.
const MAX_MAX_ROOMS: int = 1000
const _COMMON: Array[String] = ["--port"]
const _HOST_ONLY: Array[String] = ["--seed", "--players"]
const _ROOMS_ONLY: Array[String] = ["--max-rooms"]

## True for `--rooms`, false for `--host`.
var rooms: bool = false
var port: int = DEFAULT_PORT
var level_seed: int = DEFAULT_SEED
var players: int = DEFAULT_PLAYERS
var max_rooms: int = RoomRegistry.DEFAULT_MAX_ROOMS
## Why the options were refused, in one line; empty when they were read.
var error: String = ""


## True when `args` ask for the dedicated server in either mode.
static func requested(args: PackedStringArray) -> bool:
	return args.has(HOST) or args.has(ROOMS)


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
		elif (name == HOST or name == ROOMS) and word == name:
			seen[name] = true
		elif _COMMON.has(name) or _HOST_ONLY.has(name) or _ROOMS_ONLY.has(name):
			seen[name] = true
			var value: String = ""
			if word.contains("="):
				value = word.substr(name.length() + 1)
			elif index < args.size():
				value = args[index]
				index += 1
			options._take(name, value)
		else:
			options.error = "unknown option %s (the server takes --host or --rooms, --port, --seed, --players and --max-rooms)" % word
	if options.error.is_empty():
		options._check_mode(seen)
	return options


func _check_mode(seen: Dictionary[String, bool]) -> void:
	if seen.has(HOST) and seen.has(ROOMS):
		error = "--host and --rooms are two servers; give one of them"
		return
	if not seen.has(HOST) and not seen.has(ROOMS):
		error = "--host or --rooms is missing"
		return
	rooms = seen.has(ROOMS)
	var others: Array[String] = _HOST_ONLY if rooms else _ROOMS_ONLY
	for name: String in others:
		if seen.has(name):
			error = "%s is not an option of %s" % [name, ROOMS if rooms else HOST]
			return
	if rooms and not seen.has("--port"):
		port = DEFAULT_ROOMS_PORT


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
		"--max-rooms":
			if number < 1 or number > MAX_MAX_ROOMS:
				error = "--max-rooms must be from 1 to %d, not %d" % [MAX_MAX_ROOMS, number]
			max_rooms = number
