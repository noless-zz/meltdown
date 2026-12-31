class_name CoopLobbyDealPost
extends RefCounted

## The words two headsets say to each other to carry out an agreed list between
## their saves, and to finish one that was cut (#3336, COOP-8, MP-8, decision record
## 0031). This is a pilot's end: `say` and `take` words. What they mean for a save is
## known in `meta/`, so `CoopStationDeals` speaks and answers them; the host's
## `CoopLobbyDealTable` passes them on between any two of its pilots.
##
## A word is a DEAL message (`CoopLobbyDealMessages`) with, after the list's number:
## id u8 of the other pilot (from a client who it is for, from the host who says it),
## word u8, ask u32, value u32, how many deal numbers u8, each u32.
##
##   WHO    I am the pilot with lasting number `value`. How did our deals end? This
##          is my question number `ask`.
##   STATE  My answer to your question `ask`, 0 for one nobody asked: `value` is my
##          deal that is still pending with you, 0 for none, `numbers` those I have
##          done with you.
##   GO     I am second for this list. Set aside what you give, for deal `value`.
##   ASIDE  It is set aside. Now it is yours to do.
##   DONE   Deal `value` is in my save.
##   NO     I do not do deal `value` and never will.
##
## Everything runs in order over one reliable channel by way of the host, so an
## answer to WHO is always later than whatever its pilot was sent before.

const WHO: int = 0
const STATE: int = 1
const GO: int = 2
const ASIDE: int = 3
const DONE: int = 4
const NO: int = 5
## Two pilots have one or two at a time; this only keeps a word small.
const MOST_NUMBERS: int = 32

var _out: Array[PackedByteArray] = []
var _in: Array[Dictionary] = []


## Has `word` go to player `to`, about list `list` of this lobby (0 for none).
func say(to: int, word: int, value: int, list: int = 0, ask: int = 0, numbers: Array[int] = []) -> void:
	_out.append(encode(list, to, word, ask, value, numbers))


## What was said to this pilot since the last call, in order: each with "id" of who
## said it, "number" of the list, "word", "ask", "value" and "numbers".
func take() -> Array[Dictionary]:
	var words: Array[Dictionary] = _in
	_in = []
	return words


## What is to go to the host now.
func take_due() -> Array[PackedByteArray]:
	var due: Array[PackedByteArray] = _out
	_out = []
	return due


func hear(message: Dictionary) -> void:
	_in.append(message)


static func encode(list: int, id: int, word: int, ask: int, value: int, numbers: Array[int]) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyDealMessages.head(CoopLobbyDealMessages.WORD, list)
	bytes.append(id)
	bytes.append(word)
	CoopLobbyWire.put_u32(bytes, ask)
	CoopLobbyWire.put_u32(bytes, value)
	var sent: Array[int] = numbers.slice(-MOST_NUMBERS)
	bytes.append(sent.size())
	for number: int in sent:
		CoopLobbyWire.put_u32(bytes, number)
	return bytes


## The same word as `message`, said by or to player `id`.
static func encode_again(message: Dictionary, id: int) -> PackedByteArray:
	return encode(message["number"], id, message["word"], message["ask"], message["value"], message["numbers"])


static func read(reader: Dictionary, message: Dictionary) -> void:
	message["id"] = CoopLobbyWire.read_byte(reader)
	message["word"] = CoopLobbyWire.read_byte(reader)
	message["ask"] = CoopLobbyWire.read_u32(reader)
	message["value"] = CoopLobbyWire.read_u32(reader)
	var numbers: Array[int] = []
	var count: int = CoopLobbyWire.read_byte(reader)
	if reader["error"] == "" and (message["word"] > NO or count > MOST_NUMBERS):
		reader["error"] = "a deal's word %d with %d numbers" % [message["word"], count]
	for _number: int in mini(count, MOST_NUMBERS):
		numbers.append(CoopLobbyWire.read_u32(reader))
	message["numbers"] = numbers
