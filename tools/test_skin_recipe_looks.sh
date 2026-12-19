#!/usr/bin/env bash
# Checks the high_vis and calm skin pack recipes and the five packs' steps in
# docs/skins.md (#2198, SKN-2, CMF-6, ARC-3). high_vis keeps its safety yellow
# sparing and off robots, hazards, pickups and the mine walls, and bans orange and
# red; calm asks for low contrast and large soft shapes and bans fine detail, and
# it stays a skin the pilot picks: nothing under game/ names it, so no comfort
# preset can select it. Both recipes passing the recipe check and building a pack
# through the stand-in ComfyUI is in tools/test_skin_recipes.sh. winter_holiday's mine
# wall shows snow (#2277), checked on its prompt and, with stand-in pictures, by
# tools/skin_look.py. Needs python3.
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
# The shipped pack's own folder (#2771) names its recipe as provenance and is no wiring.
calm_pack="$tools/../game/data/skins/calm"
output="$(grep -rlE '(^|[^a-z_])calm\.json|skin_recipes/calm' "$tools/../game" | grep -vF "$calm_pack/" || true)"
output="$output$(find "$tools/../game" -path "$calm_pack" -prune -o -type f \( -iname '*skin*' -o -iname '*comfort*' -o -iname '*preset*' -o -iname 'dev_menu*' \) \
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

# #2277, SKN-2: winter_holiday's mine wall reads as winter. Its composed prompt starts
# with snow (the recipe replaces the prompt file's "dark grey-brown" and "muted colours",
# the words the model weighs most) and asks plainly for snow on the ledges; the plain
# prompt is unchanged; a replacement whose words left the prompt file stops the run;
# and the recipe's look asks for a snowy share that leaves most of the wall mid-dark.
output="$(python3 - "$tools" <<'PY' 2>&1
import json, sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import skin_recipes, skin_workbench
tools = sys.argv[1]
targets = list(json.load(open(skin_recipes.SLOTS))["targets"].keys())
recipe = skin_recipes.load("winter_holiday", targets)
prompt, negative = skin_workbench.read_prompt("%s/../game/data/skin_prompts/mine_wall_rock.md" % tools)
winter = skin_recipes.compose(prompt, negative, recipe, "mine_wall_rock", "")[0]
plain = skin_recipes.compose(prompt, negative, None, "mine_wall_rock", "")[0]
bad = []
if not winter.startswith("seamless tileable texture, rough dark blue-grey rock face under snow and frost"):
	bad.append("the winter prompt does not open with snow: %s" % winter[:90])
for word in ("grey-brown", "muted colours", "thin snow", "light frost"):
	if word in winter:
		bad.append("the winter prompt still asks for %s" % word)
if "snow lying along the rock ledges" not in winter:
	bad.append("the winter prompt does not ask plainly for snow on the ledges")
if plain != prompt or "grey-brown" not in plain:
	bad.append("the plain prompt changed")
broken = dict(recipe, replace={"mine_wall_rock": {"no such words": "snow"}})
try:
	skin_recipes.compose(prompt, negative, broken, "mine_wall_rock", "")
	bad.append("a replacement whose words are not in the prompt went through")
except skin_recipes.RecipeError as error:
	if "no \"no such words\" to replace" not in str(error):
		bad.append("the stop does not name the missing words: %s" % error)
least, most = recipe["look"]["mine_wall_rock"]["white_share"]
if not (0.1 <= least and most <= 0.5):
	bad.append("the look's white share %s to %s is not visible snow on a mostly mid-dark wall" % (least, most))
for broken_look in ({"mine_wall_rock": {"white_share": [0.6, 0.2], "differs_by": 0.1}},
		{"no_slot": {"white_share": [0.1, 0.2], "differs_by": 0.1}}, {"mine_wall_rock": {"differs_by": 2}}):
	if not skin_recipes.problems(dict(recipe, look=broken_look), "winter_holiday", targets, []):
		bad.append("a broken look passed the check: %s" % broken_look)
if not skin_recipes.problems(dict(recipe, replace={"mine_wall_rock": {"a": 3}}), "winter_holiday", targets, []):
	bad.append("a broken replace passed the check")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
	pass "winter_holiday: the mine wall's prompt opens with snow, the plain one is unchanged, the look is checked"
else
	fail "winter_holiday: the mine wall's prompt opens with snow, the plain one is unchanged, the look is checked"
fi

# #2277: tools/skin_look.py measures a made wall against the plain one of the same seed.
# Stand-in pictures: a plain dark rock; a winter one with a third of it snow; a white
# wall (too bright for SKN-2); and a copy of the plain one (no recipe showing).
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
python3 - "$tools" "$work" <<'PY'
import sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import skin_png
size = 64
def picture(name, white_every):
	rgba = bytearray()
	for index in range(size * size):
		snow = white_every and index % white_every == 0
		rgba += bytes((235, 240, 248, 255) if snow else (70, 66, 60, 255))
	skin_png.write("%s/%s.png" % (sys.argv[2], name), size, size, rgba, False)
picture("plain", 0)
picture("winter", 3)
picture("white", 1)
PY
cp "$work/plain.png" "$work/same.png"
look() {
	status=0
	output="$(python3 "$tools/skin_look.py" winter_holiday mine_wall_rock "$work/$1.png" "$work/plain.png" 2>&1)" || status=$?
}
look winter
if [ "$status" -eq 0 ] && grep -q '^ok   white share 0.33' <<< "$output" && grep -q '^ok   colour difference' <<< "$output"; then
	pass "skin_look: a third of the wall snowy and unlike the plain wall passes"
else
	fail "skin_look: a third of the wall snowy and unlike the plain wall passes"
fi
look white
if [ "$status" -eq 1 ] && grep -q '^FAIL white share 1.00' <<< "$output"; then
	pass "skin_look: an all-white wall fails, so robots and pickups still read against it (SKN-2)"
else
	fail "skin_look: an all-white wall fails, so robots and pickups still read against it (SKN-2)"
fi
look same
if [ "$status" -eq 1 ] && grep -q '^FAIL white share 0.00' <<< "$output" && grep -q '^FAIL colour difference' <<< "$output"; then
	pass "skin_look: a wall no different from the plain one fails, as the owner's did"
else
	fail "skin_look: a wall no different from the plain one fails, as the owner's did"
fi
status=0
output="$(python3 "$tools/skin_look.py" calm mine_wall_rock "$work/winter.png" "$work/plain.png" 2>&1)" || status=$?
if [ "$status" -eq 1 ] && grep -qx 'Stopped: recipe calm has no look for mine_wall_rock to measure' <<< "$output"; then
	pass "skin_look: a recipe slot with no look says so in one line"
else
	fail "skin_look: a recipe slot with no look says so in one line"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All skin recipe look checks passed"
