#!/usr/bin/env bash
# Checks the high_vis and calm skin pack recipes and the five packs' steps in
# docs/skins.md (#2198, SKN-2, CMF-6, ARC-3). high_vis keeps its safety yellow
# sparing and off robots, hazards, pickups and the mine walls, and bans orange and
# red; calm asks for low contrast and large soft shapes and bans fine detail, and
# it stays a skin the pilot picks: nothing under game/ names it, so no comfort
# preset can select it. Both recipes passing the recipe check and building a pack
# through the stand-in ComfyUI is in tools/test_skin_recipes.sh. Needs python3.
# Usage: tools/test_skin_recipe_looks.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
failures=0
output=""

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# #2198, SKN-2: high_vis and calm say how hazards, pickups and robots stay readable.
# high_vis bans orange and red, and its safety yellow sits in at most three slots,
# never on robots, hazards, pickups or the mine walls. calm's shared words ask for
# low contrast and large soft shapes, its negative bans fine detail, high contrast
# and busy patterns, and no slot asks for fine, sharp or busy detail.
output="$(python3 - "$tools/skin_recipes" <<'PY' 2>&1
import json, re, sys
folder = sys.argv[1]
bad = []
recipes = {}
for recipe_id in ("high_vis", "calm"):
	recipes[recipe_id] = json.load(open("%s/%s.json" % (folder, recipe_id)))
	for group in ("hazards", "pickups", "robots"):
		if len(recipes[recipe_id]["readability"].get(group, "").split()) < 8:
			bad.append("%s: readability for %s is not a sentence" % (recipe_id, group))
high_vis = recipes["high_vis"]
for word in ("orange", "red"):
	if not re.search(r"\b%s\b" % word, high_vis["negative"]):
		bad.append("high_vis: the negative does not ban %s" % word)
yellow = [slot for slot, words in high_vis["slots"].items() if "yellow" in words]
if len(yellow) > 3:
	bad.append("high_vis: safety yellow in %d slots, not sparingly: %s" % (len(yellow), ", ".join(yellow)))
for slot in ("robots", "hazards", "pickups", "mine_wall_rock"):
	if re.search(r"\b(yellow|orange|red)\b", high_vis["slots"][slot]):
		bad.append("high_vis: slot %s takes a safety colour" % slot)
calm = recipes["calm"]
for phrase in ("low contrast", "large soft"):
	if phrase not in calm["words"]:
		bad.append("calm: the shared words do not ask for %s" % phrase)
for phrase in ("fine detail", "high contrast", "busy pattern"):
	if phrase not in calm["negative"]:
		bad.append("calm: the negative does not ban %s" % phrase)
for slot, words in list(calm["slots"].items()) + [("words", calm["words"])]:
	found = re.search(r"\b(fine|thin|sharp|detailed|intricate|busy|stripes?|rivets?|speckled?|high contrast)\b", words)
	if found:
		bad.append("calm: %s asks for %s" % (slot, found.group(1)))
if "not a comfort setting" not in calm["purpose"]:
	bad.append("calm: the purpose line does not say it is not a comfort setting")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
	pass "high_vis and calm: readability lines; high_vis's safety yellow sparing; calm asks for low contrast and no fine detail"
else
	fail "high_vis and calm: readability lines; high_vis's safety yellow sparing; calm asks for low contrast and no fine detail"
fi

# #2198, CMF-6, ARC-3: calm stays a skin, not a setting. No file under game/ names
# the recipe's file, and no skin, comfort, preset or dev menu file has "calm" as an
# id or a value (the music table's calm layer and the wall_calm check are unrelated).
output="$(grep -rlE '(^|[^a-z_])calm\.json|skin_recipes/calm' "$tools/../game" || true)"
output="$output$(find "$tools/../game" -type f \( -iname '*skin*' -o -iname '*comfort*' -o -iname '*preset*' -o -iname 'dev_menu*' \) \
	-exec grep -liE '"calm"' {} + || true)"
if [ -z "$output" ]; then
	pass "calm: nothing under game/ names the recipe; it is never wired to a comfort preset"
else
	fail "calm: nothing under game/ names the recipe; it is never wired to a comfort preset"
fi

# #2198: docs/skins.md lists the five packs in order, each with its make, preview and
# push commands, and says how to switch them in the dev menu.
output="$(python3 - "$tools/../docs/skins.md" <<'PY' 2>&1
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
start = text.find("#### The five packs")
section = text[start:text.find("\n#", start + 1)] if start >= 0 else ""
order = ["winter_holiday", "future", "retro", "high_vis", "calm"]
bad = []
if not section:
	bad.append("docs/skins.md has no five packs section")
made = re.findall(r"skin_workbench\.ps1 -Recipe (\w+)$", section, re.M)
if made != order:
	bad.append("make commands in the order %s, not %s" % (made, order))
for pack in order:
	lines = ["tools\\skin_workbench.ps1 -Recipe %s" % pack, "tools\\skin_preview.ps1 %s -Root" % pack,
		"tools\\push_skin.ps1 $HOME\\skins\\%s" % pack]
	positions = [section.find(line) for line in lines]
	if -1 in positions or positions != sorted(positions):
		bad.append("%s: make, preview and push are not all there in that order" % pack)
if "dev menu, Display, Skin" not in section:
	bad.append("the section does not say how to switch packs in the dev menu")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
	pass "docs/skins.md: the five packs in order, each made, previewed and pushed, then switched in the dev menu"
else
	fail "docs/skins.md: the five packs in order, each made, previewed and pushed, then switched in the dev menu"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All skin recipe look checks passed"
