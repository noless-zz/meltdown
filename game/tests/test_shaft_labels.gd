extends RefCounted

## Each shaft's label says what its own numbers say (#2657, RUN-1, ARC-4).
## `ShaftPanelLines` works the cards' lines out from the numbers, but the label
## beside them in the shaft file is typed, so it can drift from them: "Long
## drop: more robots, richer seams" had fewer rare components than a plain
## shaft. A label is "<short name>: <claim>, <claim>, <claim>", one claim for
## each of `ShaftPanelLines.SOURCES`: a word of `TRENDS` and a noun of `NOUNS`.
## A claim is true when `ShaftPanelLines.percent_of` has that sign; a claim with
## "most", "fewest" or "fastest" also needs no other shaft in the file beyond it.

## The second file holds the run the bots fly, with the first three shafts.
const FILES: Array[String] = ["res://data/run/shafts.json", "res://tests/fixtures/shafts_three_kinds.json"]
const SHORT_NAMES: Dictionary[String, String] = {"steady": "Service lift", "deep": "Long drop",
	"hot": "Vent shaft", "sump": "Coolant sump", "crawl": "Cable crawl", "chute": "Ore chute"}
## The sign of the change each word claims. "few" and "richer" are the words of
## the old labels, kept so that those are read and refused, not just unknown.
const TRENDS: Dictionary[String, int] = {"more": 1, "most": 1, "faster": 1, "fastest": 1, "richer": 1,
	"usual": 0, "few": -1, "fewer": -1, "fewest": -1, "slower": -1, "slowest": -1}
const EXTREMES: Array[String] = ["most", "fastest", "fewest", "slowest"]
const NOUNS: Dictionary[String, String] = {"robots": "robots", "alarm": "alarm", "rare finds": "finds",
	"seams": "finds"}


static func _offer(path: String) -> ShaftOffer:
	return ShaftOffer.build(FileAccess.get_file_as_string(path))


static func _percent(offer: ShaftOffer, kind: String, source: String) -> int:
	return ShaftPanelLines.percent_of(source, offer.risks[kind], offer.rewards[kind])


## What is wrong with one claim of `kind`'s label, or "". Adds the claim's
## source to `claimed`.
static func _claim_problem(offer: ShaftOffer, kind: String, claim: String, claimed: Array[String]) -> String:
	var word: String = claim.get_slice(" ", 0)
	var source: String = NOUNS.get(claim.substr(word.length()).strip_edges(), "")
	if source == "" or not TRENDS.has(word):
		return "\"%s\" is not a trend and a source" % claim
	if claimed.has(source):
		return "\"%s\" is a second claim about %s" % [claim, source]
	claimed.append(source)
	var percent: int = _percent(offer, kind, source)
	if signi(percent) != TRENDS[word]:
		return "\"%s\", but %s change by %+d%%" % [claim, source, percent]
	if EXTREMES.has(word):
		for other: String in offer.kinds:
			if (_percent(offer, other, source) - percent) * TRENDS[word] > 0:
				return "\"%s\", but %s goes beyond it" % [claim, other]
	return ""


## Everything wrong with `kind`'s label against its own numbers.
static func _problems(offer: ShaftOffer, kind: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var claimed: Array[String] = []
	for claim: String in HubDoor.label_tail(offer.labels[kind]).split(","):
		var problem: String = _claim_problem(offer, kind, claim.strip_edges(), claimed)
		if problem != "":
			found.append("%s: %s" % [kind, problem])
	for source: String in ShaftPanelLines.SOURCES:
		if not claimed.has(source):
			found.append("%s: nothing said about %s" % [kind, source])
	return found


func test_every_label_says_what_its_numbers_say() -> String:
	var found: PackedStringArray = PackedStringArray()
	for path: String in FILES:
		var offer: ShaftOffer = _offer(path)
		if offer.kinds.is_empty():
			return "%s: no shafts, %s" % [path, offer.error]
		for kind: String in offer.kinds:
			found.append_array(_problems(offer, kind))
	return "; ".join(found)


## The two labels the issue names are refused for what they claim, so the test
## above cannot pass by not reading them.
func test_the_old_labels_are_refused_for_their_claims() -> String:
	var offer: ShaftOffer = _offer(FILES[0])
	offer.labels["deep"] = "Long drop: more robots, richer seams"
	offer.labels["crawl"] = "Cable crawl: few robots, faster alarm, fewer rare finds"
	var deep: String = "; ".join(_problems(offer, "deep"))
	if not deep.contains("\"richer seams\", but finds change by -10%"):
		return "the long drop's old label gives: %s" % deep
	var crawl: String = "; ".join(_problems(offer, "crawl"))
	if crawl != "crawl: \"few robots\", but robots change by +0%":
		return "the cable crawl's old claim gives: %s" % crawl
	offer.labels["deep"] = "Long drop: most robots, faster alarm, fewer rare finds"
	var most: String = "; ".join(_problems(offer, "deep"))
	return "" if most.contains("goes beyond it") else "a false \"most robots\" gives: %s" % most


## The cards, the door and the panel's shapes go by the short name.
func test_the_short_names_stay() -> String:
	for path: String in FILES:
		var offer: ShaftOffer = _offer(path)
		for kind: String in offer.kinds:
			var name: String = HubDoor.short_name(offer.labels[kind])
			if name != SHORT_NAMES.get(kind, ""):
				return "%s: %s is called \"%s\"" % [path, kind, name]
	return ""
