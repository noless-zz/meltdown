extends RefCounted

## Each co-op player's comfort preset is their own (COOP-6, CMF-9, ARC-3,
## #2307). A preset only shapes its own player's turn input before it is sent
## (`ComfortInputFilter`); the host and every client then step the same packets,
## so presets 1 and 4 side by side give identical state on every machine, and a
## player switching preset reaches no one else.

const TICKS: int = 180
## Player 0 switches preset here in the switching run.
const SWITCH_TICK: int = 60


## What player `player` holds on the stick at `tick`, before their preset. Yaw
## only, so no roll builds up for auto-level to correct. Player 0 thrusts and
## turns hard the whole run, so a preset switch at `SWITCH_TICK` changes what
## they send; player 1 turns for the first second, then thrusts alone.
static func _stick(player: int, tick: int) -> ShipInput:
	var yaw: float = 1.0 if player == 0 else 0.0
	if player == 1 and tick < SWITCH_TICK:
		yaw = -0.6
	return ShipInput.from_floats(Vector3(0.0, 0.0, -1.0),
		Vector3(0.0, yaw * ThumbstickMapping.MAX_YAW_RATE, 0.0))


## Flies host, client 0 and client 1 together for `TICKS` ticks, player `i`
## filtered by `presets[i]` and player 0 moved to `switch_to` at `SWITCH_TICK`
## (0 for no switch). Returns each tick's hashes as [host, client 0, client 1],
## then the bytes each player sent, as one final entry.
static func _fly(presets: Array[int], switch_to: int = 0) -> Array:
	var host: Sim = Sim.new(2307, 2)
	var clients: Array[Sim] = [Sim.new(2307, 2), Sim.new(2307, 2)]
	host.set_start_pose(1, Vector3(6.0, 0.0, 0.0), Basis.IDENTITY)
	for client: Sim in clients:
		client.set_start_pose(1, Vector3(6.0, 0.0, 0.0), Basis.IDENTITY)
	var filters: Array[ComfortInputFilter] = []
	for number: int in presets:
		filters.append(ComfortInputFilter.new(ComfortPresetFiles.load_number(number)))
	var hashes: Array = []
	var sent: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
	for tick: int in TICKS:
		if tick == SWITCH_TICK and switch_to != 0:
			filters[0] = ComfortInputFilter.new(ComfortPresetFiles.load_number(switch_to))
		var packets: Array[PackedByteArray] = []
		for player: int in 2:
			# Each player filters on their own machine, against their own ship there.
			var own: ShipState = clients[player].ships[player]
			var packet: PackedByteArray = NetMessages.encode_input(tick, player,
				filters[player].filter(_stick(player, tick), own.orientation))
			packets.append(packet)
			sent[player].append_array(packet)
		for sim: Sim in [host, clients[0], clients[1]]:
			var inputs: Array[ShipInput] = []
			for packet: PackedByteArray in packets:
				inputs.append(NetMessages.decode(packet)["input"])
			sim.step(inputs)
		hashes.append([host.state_hash(), clients[0].state_hash(), clients[1].state_hash()])
	hashes.append(sent)
	return hashes


func test_presets_1_and_4_side_by_side_give_identical_state_everywhere() -> String:
	var run: Array = _fly([1, 4])
	for tick: int in TICKS:
		var at: Array = run[tick]
		if at[0] != at[1] or at[0] != at[2]:
			return "tick %d: host %d, client 0 %d, client 1 %d" % [tick, at[0], at[1], at[2]]
	# The presets did shape each player's own turn: anchored snaps, unrestricted
	# turns smoothly, so the two players' packets differ.
	var sent: Array = run[TICKS]
	if sent[0] == sent[1]:
		return "test is wrong: both players sent the same bytes"
	return ""


func test_one_player_changing_preset_reaches_no_one_else() -> String:
	var kept: Array = _fly([1, 4])
	var switched: Array = _fly([1, 4], 3)
	for tick: int in TICKS:
		var at: Array = switched[tick]
		if at[0] != at[1] or at[0] != at[2]:
			return "tick %d after player 0 switched: host %d, client 0 %d, client 1 %d" % [tick, at[0], at[1], at[2]]
	var kept_sent: Array = kept[TICKS]
	var switched_sent: Array = switched[TICKS]
	# The switch must reach player 0's own packets, or this test proves nothing.
	if switched_sent[0] == kept_sent[0]:
		return "test is wrong: player 0 sent the same bytes after switching preset"
	if switched_sent[1] != kept_sent[1]:
		return "player 1 sent different inputs after player 0 switched preset"
	return ""


func test_no_preset_value_travels_in_an_input_packet() -> String:
	var fields: Array[String] = []
	fields.append_array(NetMessages.VECTOR_FIELDS)
	fields.append_array(NetMessages.BOOL_FIELDS)
	var preset_fields: Array[String] = []
	for property: Dictionary in ComfortPreset.new().get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			preset_fields.append(property["name"])
	for field: String in fields:
		if preset_fields.has(field):
			return "input packet field %s is also a comfort preset field" % field
	return "" if preset_fields.size() > 5 else "test is wrong: read only %d preset fields" % preset_fields.size()
