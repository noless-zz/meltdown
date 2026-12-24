class_name CoopStationLan
extends RefCounted

## How the Co-op station listens for games on this network (#2293, #2701,
## MP-5), split out of `CoopStation`: only while its first screen is up, bound
## on first use, and a port refused (another app or a station not yet let go
## of it) tried again every `RETRY_SECONDS` rather than never. The listener
## itself drops what queued while nobody listened (`LanListener.poll`).

const RETRY_SECONDS: float = 2.0

## Station time at which a refused bind is tried again; 0 tries at once.
var retry_at: float = 0.0


## Hears `lan` at station time `seconds` while `on_menu`. True when the list of
## games changed, so the station redraws.
func poll(lan: LanListener, on_menu: bool, seconds: float) -> bool:
	if lan == null or not on_menu:
		return false
	if not lan.bound() and seconds >= retry_at:
		retry_at = 0.0 if lan.listen_again() == OK else seconds + RETRY_SECONDS
	var before: int = lan.hosts().hash()
	lan.poll(seconds)
	return lan.hosts().hash() != before
