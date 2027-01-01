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
## - how many roles there are (1), each as its id;
## - how many kinds of place there are (1), each as the number of its role (1), its
##   rank (1) and what is there (1), as in `BaseCardPlaces`;
## - how many stories are written out (1), each as a text;
## - how many places (4), each as the number of its kind (1);
## - for each `TOLD` in that order, the number of their story (1).
## The places are the crew in its order with the empty places between them, each
## before the first of the pilot's own miners who came after it. So a miner who left
## is one byte, one who came two, and no place can be wrong.
##
## A story both headsets know goes by its number in `CrewStories.named`; the ones
## written out count on from `CrewStories.NAMED`. Roles and slots go by name, so a
## card never depends on the order of another data file. `BaseCardFit` makes a card
## small enough for a lobby.

## Raised with every change of the layout; another one is refused.
## Version 2 added the empty places and the stories brought along (#3333). Version 3
## gives each of both one byte and names the stories both headsets know (#3371).
const VERSION: int = 3
const KINDS_MAX: int = 255
const KIND_BYTES: int = 3
## Most different stories that can be written out.
const STORIES_MAX: int = 256 - CrewStories.NAMED

var _bytes: PackedByteArray
var _at: int = 0
## The first thing found wrong; every later read then gives 0 or "".
var _error: String = ""
## The miners who brought a story, by index in the crew.
var _tellers: Array[int] = []


func _init(bytes: PackedByteArray) -> void:
	_bytes = bytes


## The bytes of `card`; empty for one with an error, with more kinds of place or
## stories than a byte counts, or with places or stories outside its crew. `named` is
## `CrewStories.named` unless a test says otherwise, here and in `read`.
static func write(card: BaseCard, named: Array[String] = CrewStories.named()) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	if card.error != "" or card.brought.keys().any(func(miner: int) -> bool: return miner >= card.crew_roles.size()) \
			or CrewPlaces.problem(card.empty_places, card.crew_roles.size() - card.brought.size()) != "":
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
	return bytes if _put_crew(bytes, card, named) else PackedByteArray()


## False when a byte cannot count the kinds of place or the stories.
static func _put_crew(bytes: PackedByteArray, card: BaseCard, named: Array[String]) -> bool:
	var roles: Dictionary[String, int] = {}
	var kinds: Dictionary[Array, int] = {}
	var texts: Dictionary[String, int] = {}
	var told: PackedByteArray = PackedByteArray()
	var places: PackedByteArray = PackedByteArray()
	for place: Array in BaseCardPlaces.of(card):
		var kind: Array = [roles.get_or_add(place[0], roles.size()), place[1], place[2]]
		if kinds.get_or_add(kind, kinds.size()) == KINDS_MAX:
			return false
		places.append(kinds[kind])
		if place[2] == BaseCardPlaces.TOLD:
			var number: int = named.find(place[3])
			if number < 0:
				number = CrewStories.NAMED + texts.get_or_add(place[3], texts.size())
			if texts.size() > STORIES_MAX:
				return false
			told.append(number)
	bytes.append(roles.size())
	for role: String in roles:
		_put_text(bytes, role)
	bytes.append(kinds.size())
	for kind: Array in kinds:
		bytes.append_array(PackedByteArray(kind))
	bytes.append(texts.size())
	for text: String in texts:
		_put_text(bytes, text)
	_put_number(bytes, places.size(), 4)
	bytes.append_array(places)
	bytes.append_array(told)
	return true


## The card `write` wrote, or one with `error` set. An upgrade `tree` does not
## know, or that does not go in its slot here, reads as an empty slot, so the
## ship of a newer build can still be shown. `ranks` is the shipped file's when
## null.
static func read(bytes: PackedByteArray, roles: CrewRoles, tree: UpgradeTree, ranks: CrewRanks = null,
		named: Array[String] = CrewStories.named()) -> BaseCard:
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
	from._read_crew(card, roles, known, named)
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


func _read_crew(card: BaseCard, roles: CrewRoles, ranks: CrewRanks, named: Array[String]) -> void:
	var names: Array[String] = []
	for _role: int in _number(1):
		names.append(_text("role"))
		if _error == "" and not roles.has_role(names[-1]):
			_refuse("unknown role \"%s\"" % names[-1])
		if _error != "":
			return
	var kinds: Array[Array] = []
	for _kind: int in _number(1):
		var role: int = _number(1)
		var rank: int = _number(1)
		var what: int = _number(1)
		if _error == "" and role >= names.size():
			_refuse("it names role %d of %d" % [role + 1, names.size()])
		if _error == "" and what > BaseCardPlaces.GONE:
			_refuse("a place holds %d, %d is the highest" % [what, BaseCardPlaces.GONE])
		if _error != "":
			return
		# Nobody is in an empty place, so it has no rank.
		var highest: int = ranks.count() if what != BaseCardPlaces.GONE else 0
		if rank > highest:
			_refuse("unknown rank %d of \"%s\", the highest is %d" % [rank, names[role], highest])
		kinds.append([names[role], rank, what])
	var texts: Array[String] = []
	for _story: int in _number(1):
		texts.append(_text("story", true))
		_refuse(CrewStories.unfit(texts[-1]))
		if _error != "":
			return
	_read_places(card, kinds)
	_read_told(card, texts, named)


## Those who brought a story get "" here; `_read_told` has the stories.
func _read_places(card: BaseCard, kinds: Array[Array]) -> void:
	var places: int = _number(4)
	if _error == "" and places > _bytes.size() - _at:
		_refuse("it has %d places but %d bytes for them" % [places, _bytes.size() - _at])
	if _error != "":
		return
	var with_place: int = 0
	for i: int in places:
		var number: int = _number(1)
		if number >= kinds.size():
			_refuse("place %d is of kind %d of %d" % [i + 1, number + 1, kinds.size()])
			return
		var kind: Array = kinds[number]
		if kind[2] == BaseCardPlaces.GONE:
			card.empty_places.append(CrewPlaces.entry(with_place, kind[0]))
		else:
			if kind[2] == BaseCardPlaces.TOLD:
				_tellers.append(card.crew_roles.size())
			if kind[2] != BaseCardPlaces.OWN:
				card.brought[card.crew_roles.size()] = ""
			card.crew_roles.append(kind[0])
			card.crew_ranks.append(kind[1])
		if kind[2] == BaseCardPlaces.GONE or kind[2] == BaseCardPlaces.OWN:
			with_place += 1


func _read_told(card: BaseCard, texts: Array[String], named: Array[String]) -> void:
	# The stories are the last of it, so this one check finds both too few and too many bytes.
	if _error == "" and _tellers.size() != _bytes.size() - _at:
		_refuse("%d miners brought a story but %d bytes say which" % [_tellers.size(), _bytes.size() - _at])
	if _error != "":
		return
	for miner: int in _tellers:
		var story: int = _number(1)
		if story >= CrewStories.NAMED + texts.size():
			_refuse("a miner brought story %d of %d" % [story + 1, CrewStories.NAMED + texts.size()])
			return
		if story >= CrewStories.NAMED:
			card.brought[miner] = texts[story - CrewStories.NAMED]
		elif story < named.size():  # Without the file here they tell none, as at home.
			card.brought[miner] = named[story]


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
## `what` names it in the reason. A `story` may have spaces, or be empty.
func _text(what: String, story: bool = false) -> String:
	var length: int = _number(1)
	if _error != "" or not _has(length):
		return ""
	var text: String = ""
	for i: int in range(_at, _at + length):
		# Anything but plain ASCII would reach the screen and the log.
		if _bytes[i] < 32 or _bytes[i] >= 127 or (_bytes[i] == 32 and not story):
			_refuse("a %s has a character %d" % [what, _bytes[i]])
			return ""
		text += char(_bytes[i])
	_at += length
	if text == "" and not story:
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
