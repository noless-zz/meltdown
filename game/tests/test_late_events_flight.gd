extends RefCounted

## What two pilots are shown of their own ships over a whole level at 150 ms one
## way and 2% loss (#2961, MP-6, MP-2): every hit, kill and pickup the agreed
## game holds, though the guess missed some of them.

const NetSoakShown := preload("res://tests/net_soak_shown.gd")
const NetSoakLevel := preload("res://tests/net_soak_level.gd")
## A short level in which the guess misses events and is wrong at most once: a
## wrong guess shown before the answer came is no fault, so not every seed fits.
## It was seed 205 until #3159 gave that level 10 robots for two ships where it
## had 5: no longer short, and one pilot's guess shows two kills too many.
const LEVEL_SEED: int = 200
const LINK_SEED: int = 11
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
const PLAYERS: int = 2
## About twice the frames the level takes.
const MAX_FRAMES: int = 8000
## Frames flown on so what was agreed last is shown too.
const FRAMES_AFTER: int = 40


func test_each_pilot_is_shown_what_the_agreed_game_holds() -> String:
	var soak: NetSoakShown = NetSoakShown.new(LEVEL_SEED, LINK_SEED, LATENCY_MSEC, LOSS, true, 0, true)
	var level: NetSoakLevel = NetSoakLevel.new(LEVEL_SEED, PLAYERS)
	soak.players = PLAYERS
	soak.start_together = true
	soak.level = level
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(level.ended, MAX_FRAMES):
		problem = soak.error if not soak.error.is_empty() else "the level did not end in %d frames" % MAX_FRAMES
	if problem.is_empty():
		var last: int = soak.frames + FRAMES_AFTER
		soak.run_until(func() -> bool: return soak.frames >= last, FRAMES_AFTER + 1)
		problem = soak.check()
	var missed: int = 0
	for client: NetSoakShown.ShownClient in soak.shown_clients:
		missed += client.missed()
		if problem.is_empty() and not client.differing().is_empty():
			problem = "ship %d: %s" % [client.client.own_ship, client.differing()]
	if problem.is_empty() and missed == 0:
		problem = "the guess missed nothing, so nothing had to be made up for"
	soak.stop()
	return problem
