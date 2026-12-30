class_name BaseCardBytes
extends RefCounted

## A `BaseCard` as bytes and back (#3291, MP-1). The bytes come from another
## headset, so reading trusts nothing: whatever is wrong refuses the card with a
## reason and never crashes.
##
## Layout, numbers little-endian, a text as its length in one byte and its ASCII:
## - layout version (1 byte), story seed (4);
## - the Logbook's counters in `ProfileStats.KEYS` order (8 each);
## - how many slots hold something (1), each as slot name and upgrade id;
## - how many kinds of miner there are (1), each as role id and rank (1);
## - how many miners (4), each as the number of their kind (1).
## A miner is one byte, so a crew of 1000 stays under 2 KB. Roles and slots go by
## name, so a card never depends on the order of a data file.

## Raised with every change of the layout; another one is refused.
const VERSION: int = 1
const KINDS_MAX: int = 255

var _bytes: PackedByteArray
var _at: int = 0
## The first thing found wrong; every later read then gives 0 or "".
var _error: String = ""


func _init(bytes: PackedByteArray) -> void:
	_bytes = bytes


## The bytes of `card`; empty for one with an error, or with more kinds of miner
## than a byte counts.
static func write(card: BaseCard) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	if card.error != "":
		return bytes
	bytes.append(VERSION)
	_put_number(bytes, card.story_seed, 4)
	var counters: Dictionary = card.stats.to_dict()
	for key: String in ProfileStats.KEYS:
		_put_number(bytes, counters[key], 8)
	var slots: Array[String] = FittingSlots.filled(card.fitting)
	bytes.append(slots.size())
	for slot: String in slots:
		_put_text(bytes, slot)
		_put_text(bytes, FittingSlots.get_id(card.fitting, slot))
	var kinds: Dictionary[Array, int] = {}
	var miners: PackedByteArray = PackedByteArray()
	for i: int in card.crew_roles.size():
		var kind: Array = [card.crew_roles[i], card.crew_ranks[i]]
		if not kinds.has(kind):
			if kinds.size() == KINDS_MAX:
				return PackedByteArray()
			kinds[kind] = kinds.size()
		miners.append(kinds[kind])
	bytes.append(kinds.size())
	for kind: Array in kinds:
		_put_text(bytes, kind[0])
		bytes.append(kind[1])
	_put_number(bytes, miners.size(), 4)
	bytes.append_array(miners)
	return bytes


## The card `write` wrote, or one with `error` set. An upgrade `tree` does not
## know, or that does not go in its slot here, reads as an empty slot, so the
## ship of a newer build can still be shown. `ranks` is the shipped file's when
## null.
static func read(bytes: PackedByteArray, roles: CrewRoles, tree: UpgradeTree, ranks: CrewRanks = null) -> BaseCard:
	var known: CrewRanks = ranks if ranks != null else CrewRanks.shipped()
	if roles == null or roles.error != "" or known.error != "" or tree == null or tree.error != "":
		return BaseCard.failed("no crew roles, ranks or upgrades to read a card with")
	var from: BaseCardBytes = BaseCardBytes.new(bytes)
	var card: BaseCard = BaseCard.new()
	var version: int = from._number(1)
	if from._error == "" and version != VERSION:
		return BaseCard.failed("its layout is version %d, this build reads %d" % [version, VERSION])
	card.story_seed = from._number(4)
	if card.story_seed > StorySeed.MAX:
		from._refuse("story seed %d is more than %d" % [card.story_seed, StorySeed.MAX])
	var counters: Dictionary = {}
	for key: String in ProfileStats.KEYS:
		counters[key] = from._number(8)
	from._refuse(ProfileStats.check(counters))
	card.stats = ProfileStats.from_dict(counters)
	from._read_slots(card, tree)
	from._read_crew(card, roles, known)
	return card if from._error == "" else BaseCard.failed(from._error)


func _read_slots(card: BaseCard, tree: UpgradeTree) -> void:
	var seen: Dictionary[String, bool] = {}
	for _slot: int in _number(1):
		var slot: String = _text("slot")
		var id: String = _text("upgrade")
		if _error != "":
			return
		if seen.has(slot):
			_refuse("slot \"%s\" is there twice" % slot)
		seen[slot] = true
		# `put` says whether the slot exists, so it goes first for a strange upgrade too.
		if not FittingSlots.put(card.fitting, slot, id):
			_refuse("unknown slot \"%s\"" % slot)
		elif not _goes_in(slot, id, tree):
			FittingSlots.put(card.fitting, slot, "")


func _read_crew(card: BaseCard, roles: CrewRoles, ranks: CrewRanks) -> void:
	var kind_roles: Array[String] = []
	var kind_ranks: Array[int] = []
	for _kind: int in _number(1):
		var role: String = _text("role")
		var rank: int = _number(1)
		if _error != "":
			return
		if not roles.has_role(role):
			_refuse("unknown role \"%s\"" % role)
		if rank > ranks.count():
			_refuse("unknown rank %d of \"%s\", the highest is %d" % [rank, role, ranks.count()])
		kind_roles.append(role)
		kind_ranks.append(rank)
	var miners: int = _number(4)
	# The miners are the last of it, so this one check finds both too few and too many bytes.
	if _error == "" and miners != _bytes.size() - _at:
		_refuse("it has %d miners but %d bytes for them" % [miners, _bytes.size() - _at])
	if _error != "":
		return
	for i: int in range(_at, _bytes.size()):
		var kind: int = _bytes[i]
		if kind >= kind_roles.size():
			_refuse("miner %d is of kind %d of %d" % [i - _at + 1, kind + 1, kind_roles.size()])
			return
		card.crew_roles.append(kind_roles[kind])
		card.crew_ranks.append(kind_ranks[kind])


## Whether `Fitting.check` lets `id` into `slot` on a ship with every slot.
static func _goes_in(slot: String, id: String, tree: UpgradeTree) -> bool:
	var alone: Fitting = Fitting.new()
	FittingSlots.put(alone, slot, id)
	return Fitting.check(alone, tree, [id], {ShipTuning.UTILITY_SLOTS_KEY: Fitting.UTILITY_MAX}) == ""


## Keeps the first `reason`; "" changes nothing.
func _refuse(reason: String) -> void:
	if _error == "":
		_error = reason


## The next `size` bytes, 1, 4 or 8, as a number; 8 can come out negative.
func _number(size: int) -> int:
	if _error != "" or not _has(size):
		return 0
	_at += size
	if size == 8:
		return _bytes.decode_s64(_at - size)
	return _bytes.decode_u32(_at - size) if size == 4 else _bytes[_at - size]


## The next text, which must be an id as the data files have them or a slot name.
## `what` names it in the reason.
func _text(what: String) -> String:
	var length: int = _number(1)
	if _error != "" or not _has(length):
		return ""
	var text: String = ""
	for i: int in range(_at, _at + length):
		# Anything but plain ASCII would reach the screen and the log.
		if _bytes[i] <= 32 or _bytes[i] >= 127:
			_refuse("a %s has a character %d" % [what, _bytes[i]])
			return ""
		text += char(_bytes[i])
	_at += length
	if text == "":
		_refuse("a %s has no name" % what)
	return text


func _has(size: int) -> bool:
	if _at + size > _bytes.size():
		_refuse("it ends early, after %d bytes" % _bytes.size())
		return false
	return true


static func _put_number(bytes: PackedByteArray, number: int, size: int) -> void:
	var at: int = bytes.size()
	bytes.resize(at + size)
	if size == 8:
		bytes.encode_s64(at, number)
	else:
		bytes.encode_u32(at, number)


static func _put_text(bytes: PackedByteArray, text: String) -> void:
	var ascii: PackedByteArray = text.to_ascii_buffer()
	bytes.append(ascii.size())
	bytes.append_array(ascii)
