class_name DedicatedServer
extends RefCounted

## The headless Linux server's run (MP-3, #2292): one `NetHost` over the sim of
## a co-op header (`CoopStart`), waiting for a client per ship, stepping the
## level in lockstep with them and ending when the run ends or every client
## has left. Like `NetHost` it holds no nodes and runs only when `advance` is
## called, so a test can run it in-process beside its clients (ARC-1).
##
## A client that leaves while others stay holds the run at its tick, because
## lockstep waits for every ship's input; carrying on without it is a later
## issue's choice.

var host: NetHost = null
## True once the run is over and the socket closed.
var ended: bool = false
## Why it ended, in one line; empty while it runs.
var end_reason: String = ""
## Why it could not start, in one line; empty when it started.
var error: String = ""

var _header: Replay
var _build: String = ""
var _players: int = 0


## `header` is the co-op header every client builds its sim from too.
func _init(header: Replay, build: String = "") -> void:
	_header = header
	_build = build
	_players = header.ship_count if header != null else 0


## Builds the sim and opens `port` on `address` ("*" for every interface; 0
## asks for a free port, for tests).
func start(port: int, address: String = "*") -> Error:
	if _header == null or not _header.frames.is_empty():
		error = "the server needs a co-op header with no ticks"
		return ERR_INVALID_PARAMETER
	var sim: Sim = _header.run()
	if sim == null:
		error = "the level could not be built: %s" % _header.run_error
		return ERR_INVALID_DATA
	host = NetHost.new(sim, _build)
	var result: Error = host.start(port, address)
	if result != OK:
		error = host.error
		host = null
	return result


## Handles the network and steps every ready tick, then ends the run if it is
## over. Returns the ticks stepped.
func advance() -> int:
	if host == null or ended:
		return 0
	var stepped: int = host.poll()
	if host.started and host.sim.outcome() != ExitRule.Outcome.RUNNING:
		_end("the run ended (%s) at tick %d" % [
				ExitRule.Outcome.keys()[host.sim.outcome()].to_lower(), host.sim.tick])
	elif host.started and host.left >= _players:
		_end("every player left at tick %d" % host.sim.tick)
	return stepped


## Players connected so far, gone or not.
func joined() -> int:
	return host.client_count() if host != null else 0


## The UDP port the server listens on, once started.
func port() -> int:
	return host.port if host != null else 0


## Closes the socket; a client still connected sees a disconnect.
func stop() -> void:
	if host != null:
		host.stop()


func _end(reason: String) -> void:
	end_reason = reason
	ended = true
	host.stop()
