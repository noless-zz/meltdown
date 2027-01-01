class_name CoopWaitingTeam
extends CoopCodeTeam

## A team whose host asks every frame whether its level still waits, as the
## scene does, and whose pilot `held` takes no launch.

const RUN_SEED: int = 3101

var held: int = -1
var now_msec: float = 0.0
## When the host's level was first asked, which its 20 seconds count from.
var waits_from_msec: float = -1.0


func tick() -> void:
	now_msec += 1000.0 / NetMeter.TICKS_PER_SECOND
	super()
	if flights[0] != null:
		if waits_from_msec < 0.0:
			waits_from_msec = now_msec
		flights[0].ended_early(int(now_msec))


func take_launches() -> String:
	if held > 0 and flights[held] == null and stations[held].flight != null:
		return ""
	return super()


## Launches and flies until it is `held`'s turn and their launch has come.
func launch_all_but(player: int, players: int) -> String:
	held = player
	var problem: Array[String] = [launch(players, RUN_SEED)]
	if problem[0] == "" and not _until(func() -> bool:
			problem[0] = take_launches()
			return problem[0] != "" or stations[held].flight != null):
		return "pilot %d never had their launch" % (held + 1)
	if problem[0] == "" and CoopStartSign.missing(flights[0]) != [held]:
		return "with pilot %d held the sign names ships %s" % [held + 1, CoopStartSign.missing(flights[0])]
	return problem[0]


## The room-code server closes, telling everyone, as on a restart.
func close_server() -> void:
	for peer: ENetPacketPeer in service._connection.get_peers():
		peer.peer_disconnect()
	service.stop()


## Flies on for `msec` of game time or until the host's level ends; how long that took.
func fly_on(msec: int) -> int:
	var from: float = now_msec
	_until(func() -> bool: return now_msec - from >= msec or flights[0].end_reason != "")
	return int(now_msec - from)
