extends RefCounted

## Gate G5's automated half (#2286): four clients and a host stay in step over
## a link with 150 ms one-way latency and 2% loss (MP-2, MP-3, MP-6, MP-11).
## The session and its link clock are in `net_soak.gd`; the 30-minute soak is
## `net_soak_30min.gd`, run by hand.

const NetSoak := preload("res://tests/net_soak.gd")
const SIM_SEED: int = 2286
const LINK_SEED: int = 7
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
## A short soak, so CI stays fast: 40 seconds of play.
const SOAK_TICKS: int = 2400
const MAX_FRAMES: int = 40000
## The stall check: ticks to reach at 10% loss, and frames to allow, about 3
## minutes of link time, several times what the resending session needs.
const STALL_TICKS: int = 300
const STALL_FRAMES: int = 12000


func test_four_clients_match_the_host_at_150_ms_and_2_percent_loss() -> String:
	var soak: NetSoak = NetSoak.new(SIM_SEED, LINK_SEED, LATENCY_MSEC, LOSS)
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(func() -> bool:
			return _slowest(soak) >= SOAK_TICKS, MAX_FRAMES):
		problem = soak.error if not soak.error.is_empty() else "%d ticks did not finish in %d frames: %s" % [
				SOAK_TICKS, MAX_FRAMES, soak.summary()]
	if problem.is_empty():
		problem = soak.check()
	if problem.is_empty():
		print("  soak: ", soak.summary())
		var lost: int = 0
		for link: NetLink in soak.links:
			lost += link.lost
		if lost == 0:
			problem = "no packet was lost, so the loss was not exercised"
	soak.stop()
	return problem


func test_the_same_seed_drops_and_delays_the_same_packets() -> String:
	var a: NetLink = NetLink.new(LINK_SEED, LATENCY_MSEC, LOSS, 20)
	var b: NetLink = NetLink.new(LINK_SEED, LATENCY_MSEC, LOSS, 20)
	var other: NetLink = NetLink.new(LINK_SEED + 1, LATENCY_MSEC, LOSS, 20)
	var differs: bool = false
	var resent: int = 0
	for stream: int in 3:
		for sequence: int in 2000:
			var fate: Dictionary = a.fate(stream, sequence)
			if fate != b.fate(stream, sequence):
				return "stream %d packet %d: %s and %s" % [stream, sequence, fate, b.fate(stream, sequence)]
			differs = differs or fate != other.fate(stream, sequence)
			if int(fate["tries"]) > 1:
				resent += 1
			var delay: int = fate["delay_msec"]
			if delay < LATENCY_MSEC or delay > LATENCY_MSEC + 20 + (int(fate["tries"]) - 1) * a.resend_msec:
				return "stream %d packet %d delayed %d ms" % [stream, sequence, delay]
	if not differs:
		return "another seed gave the same fates"
	# 2% of 6000 is 120; a seeded draw stays well inside these bounds.
	if resent < 60 or resent > 200:
		return "%d of 6000 packets were resent at 2%% loss" % resent
	return ""


func test_packets_are_released_in_order_after_their_delay() -> String:
	var link: NetLink = NetLink.new(LINK_SEED, 100, 0.5)
	var peer: RefCounted = RefCounted.new()
	for i: int in 50:
		link.push(peer, PackedByteArray([i]))
	link.advance(99)
	if not link.take_due().is_empty():
		return "a packet came out before its latency"
	var order: Array[int] = []
	for step: int in 200:
		link.advance(10)
		for packet: Dictionary in link.take_due():
			order.append(PackedByteArray(packet["bytes"])[0])
	if order.size() != 50 or link.held() != 0:
		return "%d of 50 packets came out, %d still held" % [order.size(), link.held()]
	for i: int in order.size():
		if order[i] != i:
			return "packets came out in order %s" % [order]
	if link.lost == 0 or link.resends < link.lost:
		return "at 50%% loss %d packets were lost and %d resent" % [link.lost, link.resends]
	return ""


func test_without_resends_the_loss_stalls_the_session() -> String:
	# Proves the loss is really applied: with nothing resent a lost input or
	# relay is never replaced, so lockstep stops. The same seeds with resends
	# on finish, so it is the loss and nothing else that stalls it.
	var lossy: NetSoak = NetSoak.new(SIM_SEED, LINK_SEED, LATENCY_MSEC, 0.1, false)
	var problem: String = lossy.start(MAX_FRAMES)
	if not problem.is_empty():
		lossy.stop()
		# A lost hello stops the session before play: also a stall.
		return "" if problem.contains("was not accepted") else problem
	var finished: bool = lossy.run_until(func() -> bool: return _slowest(lossy) >= STALL_TICKS, STALL_FRAMES)
	var dropped: int = 0
	for link: NetLink in lossy.links:
		dropped += link.dropped
	var stalled_at: int = lossy.host.sim.tick
	lossy.stop()
	if not lossy.error.is_empty():
		return lossy.error
	if finished:
		return "%d ticks finished with %d packets dropped and never resent" % [STALL_TICKS, dropped]
	if dropped == 0:
		return "nothing was dropped"
	var resending: NetSoak = NetSoak.new(SIM_SEED, LINK_SEED, LATENCY_MSEC, 0.1, true)
	problem = resending.start(MAX_FRAMES)
	if problem.is_empty() and not resending.run_until(func() -> bool:
			return _slowest(resending) >= STALL_TICKS, STALL_FRAMES):
		problem = "with resends on, %d ticks did not finish either: %s" % [STALL_TICKS, resending.summary()]
	if problem.is_empty():
		problem = resending.check()
	resending.stop()
	if problem.is_empty():
		print("  without resends the host stalled at tick %d; with them it reached %d" % [stalled_at, STALL_TICKS])
	return problem


func _slowest(soak: NetSoak) -> int:
	var tick: int = soak.host.sim.tick
	for client: NetClient in soak.clients:
		tick = mini(tick, client.sim.tick)
	return tick
