class_name CoopHostLoss
extends RefCounted

## What a co-op client does when its host is lost (#2304, MP-8): the run pauses
## at once with the reason on screen, what had been banked so far goes into
## this player's own profile, and the player goes back to the base. There is no
## host migration.
##
## The watch itself (`CoopHostWatch`) is in `net/`; this sits beside `main.gd`
## because it joins it to the profile in `meta/`, which the net layer may not
## read. Saving happens once: the watch hands the escapes out only on the first
## end, so a host that comes back afterwards changes nothing. Nothing here
## writes simulation state (MP-2): the client's sim simply stops being stepped.

const REASON_PREFIX: String = "Host lost"

var watch: CoopHostWatch = CoopHostWatch.new()
## True from the poll the host is lost; the view shows `reason` over the run.
var paused: bool = false
## The line the pause screen shows; empty until the host is lost.
var reason: String = ""
## True once the progress is saved (or there was none) and the player should
## be taken back to the base.
var back_to_base: bool = false
## Why banking or saving failed; empty when all went well.
var error: String = ""
## How many times the profile was written by this run's end, for the tests.
var saves: int = 0

var _store: ProfileStore
var _roles: CrewRoles
var _player_id: int = 0


func _init(store: ProfileStore, roles: CrewRoles, player_id: int) -> void:
	_store = store
	_roles = roles
	_player_id = player_id


## When the run starts on this client.
func start(client: NetClient, now_msec: int) -> void:
	watch.start(client, now_msec)


## After each `client.poll()`. Returns true on the poll the host is lost; the
## connection is closed then, so a host that comes back finds no one.
func poll(client: NetClient, now_msec: int) -> bool:
	if not watch.observe(client, now_msec):
		return false
	paused = true
	reason = "%s: %s. What you banked so far is saved." % [REASON_PREFIX, watch.reason]
	client.stop()
	finish()
	return true


## A RESULTS message from the host, after each escape and at the end.
func take_results(bytes: PackedByteArray) -> String:
	return watch.take_results(bytes)


## Ends the run on this client: banks this player's escapes into the profile
## on disk and saves it once. Also the normal end, after the final results.
## Returns false, doing nothing, when the run already ended here.
func finish() -> bool:
	var out: Dictionary = watch.end(_player_id)
	if out.is_empty():
		return false
	back_to_base = true
	var escapes: Array[Dictionary] = out["escapes"]
	if escapes.is_empty():
		return true
	# Asked before the load, which writes a new pilot's first profile (#3334).
	var had_file: bool = FileAccess.file_exists(_store.path)
	var profile: Profile = _store.load_profile()
	if had_file and _store.message != "":
		# An unreadable or newer profile is never overwritten with this run alone.
		error = _store.message
		return true
	error = CoopBanking.bank(profile, _roles, out["run_seed"], escapes)
	if _store.save(profile):
		saves += 1
	else:
		error = _store.message if error == "" else "%s\n%s" % [error, _store.message]
	return true
