class_name RoomCodes
extends RefCounted

## Room codes (MP-4, #2294): five letters a player can read out and type on a
## headset keyboard. The alphabet leaves out letters that read or sound like
## another letter or a digit (B 8, I L 1, O Q 0, S 5, U V, Z 2), which leaves
## 17 letters and about 1.4 million codes.
##
## Codes come from a `RandomNumberGenerator` the caller seeds, so `net/` holds
## no unseeded randomness (ARC-1) and a test can repeat a run of codes.

const ALPHABET: String = "ACDEFGHJKMNPRTWXY"
const LENGTH: int = 5
## Draws before giving up on finding a free code; only reached when nearly
## every code is taken, which the room limit keeps far away.
const MAX_DRAWS: int = 1000


## A code not in `taken`, or "" if none was found in `MAX_DRAWS` draws.
static func fresh(rng: RandomNumberGenerator, taken: Dictionary) -> String:
	for draw: int in MAX_DRAWS:
		var code: String = ""
		for letter: int in LENGTH:
			code += ALPHABET[rng.randi_range(0, ALPHABET.length() - 1)]
		if not taken.has(code):
			return code
	return ""


## `typed` as a code: spaces and dashes dropped, upper-cased. "" when what is
## left is not `LENGTH` letters of the alphabet.
static func normalise(typed: String) -> String:
	var code: String = typed.strip_edges().replace(" ", "").replace("-", "").to_upper()
	if code.length() != LENGTH:
		return ""
	for letter: String in code:
		if not ALPHABET.contains(letter):
			return ""
	return code
