#!/usr/bin/env bash
# Checks the hazard warning colour check on the PC side (#2452, SKN-2, SKN-3,
# SKN-5): tools/make_skin.py, which the workbench packs with, says pass or fail
# for each pickup, robot and hazard colour image and refuses a pack painting one
# in the hazards' reserved pink, naming the slot and writing nothing; normal maps
# and other targets are not held to it; a recipe asking for the colour by name
# for those targets is refused, and the five shipped recipes pass. The game's
# own check (game/view/skin_warning_colour.gd) is tested in Godot; both read
# game/data/skins/warning_check.json and game/view/hazard_look.json.
# Needs python3 only.
# Usage: tools/test_skin_warning.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
slots="$tools/fixtures/make_skin/slots.json"
failures=0
output=""

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# Draws flat 16-pixel images into folder $1: one per "<slot>=<r>,<g>,<b>" argument.
draw() {
	python3 - "$tools" "$@" <<'PY'
import os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import skin_png
folder = sys.argv[2]
os.makedirs(folder, exist_ok=True)
for item in sys.argv[3:]:
	slot, colour = item.split("=")
	rgb = bytes(int(c) for c in colour.split(","))
	skin_png.write(os.path.join(folder, slot + ".png"), 16, 16, (rgb + b"\xff") * 256, False)
PY
}

make() {
	python3 "$tools/make_skin.py" "$1" "$2" --source test --generator test --licence CC0-1.0 \
		--out "$work/out" --slots "$slots" 2>&1
}

# --- images ---
draw "$work/pink" "pickups.albedo=255,38,178" "cockpit.albedo=90,90,90"
status=0
output="$(make "$work/pink" pinkpack)" || status=$?
if [ "$status" -ne 0 ] && grep -q 'pickups.albedo: 100% in the hazard warning colour (most 5%) FAIL' <<< "$output" \
		&& grep -q 'pickups.albedo is 100% in the reserved hazard warning colour' <<< "$output" \
		&& [ ! -e "$work/out/pinkpack" ]; then
	pass "a pickup image in the warning pink is shown as FAIL, refused by slot, and nothing is written"
else
	fail "a pickup image in the warning pink is shown as FAIL, refused by slot, and nothing is written"
fi

draw "$work/rock" "hazards.emission=230,60,200"
status=0
output="$(make "$work/rock" pinkrock)" || status=$?
if [ "$status" -ne 0 ] && grep -q "hazards.emission is 100% .*hide the hazards' outline" <<< "$output"; then
	pass "a hazard image in the warning pink is refused: it would hide the outline"
else
	fail "a hazard image in the warning pink is refused: it would hide the outline"
fi

draw "$work/fine" "pickups.albedo=110,112,118" "robots.albedo=204,26,20" "hazards.normal=255,38,178" \
	"cockpit.albedo=255,38,178" "robots.emission=40,200,230"
status=0
output="$(make "$work/fine" finepack)" || status=$?
if [ "$status" -eq 0 ] && [ -f "$work/out/finepack/skin.json" ] \
		&& grep -q 'pickups.albedo: 0% in the hazard warning colour (most 5%) ok' <<< "$output" \
		&& grep -q 'robots.albedo: 0% in the hazard warning colour (most 5%) ok' <<< "$output" \
		&& ! grep -q 'hazards.normal: .*warning colour' <<< "$output" \
		&& ! grep -q 'cockpit.albedo: .*warning colour' <<< "$output"; then
	pass "grey and red pickups and robots pass with an ok line; normal maps and the cockpit are not checked"
else
	fail "grey and red pickups and robots pass with an ok line; normal maps and the cockpit are not checked"
fi

# --- the same numbers as the game ---
status=0
output="$(python3 - "$tools" <<'PY' 2>&1
import json, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import skin_warning
rule = skin_warning.load_rule()
look = json.load(open(skin_warning.LOOK_FILE))
assert rule["targets"] == ["pickups", "robots", "hazards"], rule
assert rule["textures"] == ["albedo", "emission"], rule
assert skin_warning.in_band(*look["outline_color"], rule)
assert not skin_warning.in_band(0.5, 0.5, 0.5, rule)
assert not skin_warning.in_band(0.2, 0.6, 0.9, rule)
assert not skin_warning.in_band(0.1, 0.01, 0.07, rule)
game = open(os.path.join(sys.argv[1], "..", "game", "view", "skin_warning_colour.gd")).read()
assert "res://data/skins/warning_check.json" in game and "tools/skin_warning.py" in game
PY
)" || status=$?
if [ "$status" -eq 0 ]; then
	pass "the rule is the game's: its file, the hazard look's colour and band"
else
	fail "the rule is the game's: its file, the hazard look's colour and band"
fi

# --- recipes ---
mkdir -p "$work/recipes"
cp "$tools/skin_recipes/calm.json" "$work/recipes/"
python3 - "$tools/skin_recipes/calm.json" "$work/recipes" <<'PY'
import json, sys
recipe = json.load(open(sys.argv[1]))
for recipe_id, change in (("pinkbots", ("robots", "hot pink enamel plates")),
		("pinkall", ("words", "soft magenta haze over everything")),
		("pinkwalls", ("mine_wall_rock", "rose quartz veins"))):
	copy = json.loads(json.dumps(recipe))
	copy["id"] = recipe_id
	if change[0] == "words":
		copy["words"] = change[1]
	else:
		copy["slots"][change[0]] = change[1]
	json.dump(copy, open("%s/%s.json" % (sys.argv[2], recipe_id), "w"))
PY
status=0
output="$(python3 "$tools/skin_recipes.py" --recipes "$work/recipes" pinkbots pinkall 2>&1)" || status=$?
if [ "$status" -ne 0 ] && grep -q "pinkbots: \"slots.robots\" asks for \"pink\"" <<< "$output" \
		&& grep -q "pinkall: \"words\" asks for \"magenta\"" <<< "$output"; then
	pass "a recipe asking for the warning pink for robots or in its shared words is refused"
else
	fail "a recipe asking for the warning pink for robots or in its shared words is refused"
fi

status=0
output="$(python3 "$tools/skin_recipes.py" --recipes "$work/recipes" pinkwalls 2>&1)" || status=$?
if [ "$status" -eq 0 ]; then
	pass "pink words for a mine wall are left to the recipe"
else
	fail "pink words for a mine wall are left to the recipe"
fi

status=0
output="$(python3 "$tools/skin_recipes.py" 2>&1)" || status=$?
if [ "$status" -eq 0 ] && [ "$(grep -c '^ok ' <<< "$output")" -eq 5 ]; then
	pass "the five shipped recipes pass"
else
	fail "the five shipped recipes pass"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All skin warning colour checks passed"
