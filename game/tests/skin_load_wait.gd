class_name SkinLoadWait
extends RefCounted

## Plays the frames a chosen skin pack needs to load (#2784), for the tests
## that choose one: a thread reads it, so real time must pass between them.

const MAX_FRAMES: int = 5000


## Steps `entry` until nothing loads; "" or that it never ended. `each` is
## called after every frame.
static func until_done(entry: DevMenuSkin, each: Callable = Callable()) -> String:
	for i: int in MAX_FRAMES:
		if entry.store.loading() == "":
			return ""
		entry.step()
		if each.is_valid():
			each.call()
		OS.delay_msec(1)
	return "%s is still loading after %d frames" % [entry.store.loading(), MAX_FRAMES]
