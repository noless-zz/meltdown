class_name CoopResults
extends RefCounted

## What a co-op run banks into each player's profile (#2302, COOP-5, RUN-7):
## per escaped level, the components carried out, the miners rescued and the
## ids of the players still in the run at that escape. The host records it as
## the run goes and sends it to every client at the end; each player banks
## only the escapes they were present for (`for_player`), so a player who left
## gets nothing from after they left. Crew roles come from the run seed and the
## level (`CrewRoster.miner_seed`), so every player gains the same crew member.
##
## An escape is a plain dictionary {"level_index", "components", "rescued",
## "players"}, which `CoopBanking` in `meta/` banks without knowing this class.

const MAX_KINDS: int = 255
const MAX_COUNT: int = 0x7FFFFFFF

var run_seed: int = 0
var escapes: Array[Dictionary] = []


func _init(p_run_seed: int = 0) -> void:
	run_seed = p_run_seed


## Host: the escape of level `level_index` with `components` carried out and
## `rescued` miners, and the ids of the players connected at that moment.
## Returns "" or why it was refused, changing nothing.
func record_escape(level_index: int, components: Dictionary, rescued: int, players: Array[int]) -> String:
	if level_index < 0 or level_index > 255 or rescued < 0 or rescued > 255:
		return "level %d with %d rescued is out of range" % [level_index, rescued]
	if components.size() > MAX_KINDS:
		return "%d component kinds is more than %d" % [components.size(), MAX_KINDS]
	var counts: Dictionary[String, int] = {}
	for id: Variant in components:
		var count: Variant = components[id]
		if typeof(id) != TYPE_STRING or String(id).is_empty() or typeof(count) != TYPE_INT \
				or int(count) < 0 or int(count) > MAX_COUNT:
			return "component %s: %s is not a count" % [id, count]
		counts[id] = count
	escapes.append({"level_index": level_index, "components": counts, "rescued": rescued,
		"players": players.duplicate()})
	return ""


## The escapes player `id` was present for, in order.
func for_player(id: int) -> Array[Dictionary]:
	var present: Array[Dictionary] = []
	for escape: Dictionary in escapes:
		if (escape["players"] as Array).has(id):
			present.append(escape)
	return present


## Host: the RESULTS message for every client.
func message() -> PackedByteArray:
	return CoopLobbyMessages.encode_results(self)


func write(bytes: PackedByteArray) -> void:
	var at: int = bytes.size()
	bytes.resize(at + 9)
	bytes.encode_s64(at, run_seed)
	bytes[at + 8] = escapes.size()
	for escape: Dictionary in escapes:
		bytes.append(escape["level_index"])
		bytes.append(escape["rescued"])
		var players: Array = escape["players"]
		bytes.append(players.size())
		for id: int in players:
			bytes.append(id)
		var counts: Dictionary = escape["components"]
		bytes.append(counts.size())
		var ids: Array = counts.keys()
		ids.sort()
		for id: String in ids:
			CoopLobbyMessages.put_text(bytes, id, 1)
			var count_at: int = bytes.size()
			bytes.resize(count_at + 4)
			bytes.encode_u32(count_at, counts[id])


## Reads what `write` wrote from a `CoopLobbyMessages` reader.
static func read(reader: Dictionary) -> CoopResults:
	var results: CoopResults = CoopResults.new(CoopLobbyMessages.read_s64(reader))
	for _escape: int in CoopLobbyMessages.read_byte(reader):
		var level_index: int = CoopLobbyMessages.read_byte(reader)
		var rescued: int = CoopLobbyMessages.read_byte(reader)
		var players: Array[int] = []
		for _player: int in CoopLobbyMessages.read_byte(reader):
			players.append(CoopLobbyMessages.read_byte(reader))
		var counts: Dictionary[String, int] = {}
		for _kind: int in CoopLobbyMessages.read_byte(reader):
			var id: String = CoopLobbyMessages.read_text(reader, 1, 255)
			var count_bytes: Array[int] = []
			for _b: int in 4:
				count_bytes.append(CoopLobbyMessages.read_byte(reader))
			counts[id] = count_bytes[0] | count_bytes[1] << 8 | count_bytes[2] << 16 | count_bytes[3] << 24
		if reader["error"] == "":
			results.escapes.append({"level_index": level_index, "components": counts, "rescued": rescued,
				"players": players})
	return results
