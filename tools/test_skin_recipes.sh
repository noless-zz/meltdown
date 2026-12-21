#!/usr/bin/env bash
# Checks the skin pack recipes and -Recipe on the workbench (#2196, #2197, #2198,
# SKN-1, SKN-2, SKN-5, CMF-6, ARC-3, NAM-3, ARC-4, DEV-10): every shipped recipe covers every slot target of
# the game's slots.json, names no other slot, has every field and no banned name
# from game/tests/name_check.gd; a recipe that breaks any of these is refused.
# Against the stand-in ComfyUI (fixtures/skin_workbench/standin.py) a recipe run
# sends, for each slot, the prompt file's prompt, the recipe's shared words, the
# slot's words and -Words in that order, names the pack after the recipe and
# writes the recipe into skin.json and its name as the pack's shown name (#2787);
# an unknown recipe ends with one line naming
# the recipes there are. The future and retro recipes (#2197) each build a pack
# that passes make_skin's checks, and retro keeps its stripes broad. The high_vis
# and calm recipes (#2198) do too; their own checks are in
# tools/test_skin_recipe_looks.sh. Runs without -Recipe are checked unchanged by
# tools/test_skin_workbench.sh. Needs pwsh, python3 and jq.
# Usage: tools/test_skin_recipes.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
game_slots="$tools/../game/data/skins/slots.json"
slots="$tools/fixtures/make_skin/slots.json"
prompts="$tools/../game/data/skin_prompts"
failures=0
server_pid=""

work="$(mktemp -d)"
trap '[ -n "$server_pid" ] && kill "$server_pid" 2> /dev/null; rm -rf "$work"' EXIT

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# --- the recipe check ---
status=0
output="$(python3 "$tools/skin_recipes.py" --slots "$game_slots" 2>&1)" || status=$?
if [ "$status" -eq 0 ] && grep -qx 'ok   winter_holiday' <<< "$output" && grep -qx 'ok   future' <<< "$output" \
	&& grep -qx 'ok   retro' <<< "$output" && grep -qx 'ok   high_vis' <<< "$output" \
	&& grep -qx 'ok   calm' <<< "$output" && ! grep -q FAIL <<< "$output"; then
	pass "shipped recipes: every slot target of slots.json, no unknown slot, every field, no banned name"
else
	fail "shipped recipes: every slot target of slots.json, no unknown slot, every field, no banned name"
fi

# Writes a broken copy of winter_holiday, changed by the jq filter, as $work/bad/<id>.json.
broken() {
	local id="$1" filter="$2"
	rm -rf "$work/bad"
	mkdir -p "$work/bad"
	jq --arg id "$id" ".id = \$id | $filter" "$tools/skin_recipes/winter_holiday.json" > "$work/bad/$id.json"
	status=0
	output="$(python3 "$tools/skin_recipes.py" --slots "$game_slots" --recipes "$work/bad" 2>&1)" || status=$?
}

check_refused() {
	local label="$1" expected="$2"
	if [ "$status" -ne 0 ] && grep -qF -- "$expected" <<< "$output"; then
		pass "refused: $label"
	else
		fail "refused: $label (expected: $expected)"
	fi
}

broken missing 'del(.slots.base_walls)'
check_refused "a recipe that misses a slot target" 'misses slot "base_walls"'
broken extra '.slots.space_station = "glass"'
check_refused "a recipe that names a slot slots.json does not have" 'names slot "space_station", which slots.json does not have'
broken nofield 'del(.negative)'
check_refused "a recipe without a required field" 'lacks "negative"'
broken noread 'del(.readability.robots)'
check_refused "a recipe without a readability line for robots" '"readability" needs a line for robots'
broken banned '.slots.cockpit = "PyroShip style cockpit"'
check_refused "a banned name from the original games in a slot's words" '"slots.cockpit" has the banned name "pyro" (NAM-3)'
broken banned2 '.words = "descent mood"'
check_refused "a banned name in the shared words" '"words" has the banned name "descent" (NAM-3)'
broken wrongid '.id = "other"'
check_refused "an id that is not the file's name" '"id" must be the file'"'"'s name, "wrongid"'

# --- the workbench with -Recipe, against the stand-in ---
start_server() {
	local name="$1"
	if [ -n "$server_pid" ]; then
		kill "$server_pid" 2> /dev/null || true
		wait "$server_pid" 2> /dev/null || true
	fi
	log="$work/$name.log"
	: > "$log"
	rm -f "$work/port"
	python3 "$tools/fixtures/skin_workbench/standin.py" "$work/port" "$log" &
	server_pid=$!
	for _ in $(seq 1 100); do
		[ -s "$work/port" ] && break
		sleep 0.05
	done
	port="$(cat "$work/port")"
}

run_bench() {
	local name="$1"
	shift
	out="$work/$name"
	mkdir -p "$out"
	jq --arg server "http://127.0.0.1:$port" --arg out "$out" \
		'.server = $server | .out_dir = $out | .size = 64 | .poll_s = 0.01 | .job_timeout_s = 20' \
		"$tools/skin_workbench.json" > "$work/$name.settings.json"
	status=0
	output="$(pwsh -NoProfile -NonInteractive -File "$tools/skin_workbench.ps1" \
		-Settings "$work/$name.settings.json" -Slots "$slots" "$@" 2>&1)" || status=$?
}

# The prompt and negative each job of slot number i should carry under recipe $1
# with own words $2, built here from the files themselves rather than with
# skin_recipes.compose.
expected_prompts() {
	python3 - "$tools" "$prompts" "$tools/skin_recipes/$1.json" "$slots" "$2" <<'PY'
import json, sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import skin_workbench
recipe = json.load(open(sys.argv[3]))
words = sys.argv[5]
for slot in json.load(open(sys.argv[4]))["targets"]:
	prompt, negative = skin_workbench.read_prompt("%s/%s.md" % (sys.argv[2], slot))
	for old, new in recipe.get("replace", {}).get(slot, {}).items():
		prompt = prompt.replace(old, new)
	parts = [prompt, recipe["words"], recipe["slots"][slot], words]
	print(json.dumps({"prompt": ", ".join(p for p in parts if p), "negative": negative + ", " + recipe["negative"]}, separators=(",", ":"), ensure_ascii=False))
PY
}

# Every job's prompt and negative from the log, as the same JSON lines.
sent_prompts() {
	jq -c '{prompt: .["2"].inputs.text, negative: .["3"].inputs.text}' "$log"
}

targets="$(jq '.targets | length' "$slots")"
start_server recipe
run_bench recipe -Recipe winter_holiday -Words 'deep snow' -Seed 11
manifest="$out/winter_holiday/skin.json"
expected="$(expected_prompts winter_holiday 'deep snow' | while IFS= read -r line; do printf '%s\n%s\n%s\n' "$line" "$line" "$line"; done)"
if [ "$status" -eq 0 ] && [ "$(wc -l < "$log")" -eq $((targets * 3)) ] && [ "$(sent_prompts)" = "$expected" ]; then
	pass "-Recipe: each slot's prompt is the file's, the recipe's words, the slot's words, then -Words; the negative gains the recipe's"
else
	output="$output"$'\n'"sent:"$'\n'"$(sent_prompts | head -n 3)"$'\n'"expected:"$'\n'"$(head -n 3 <<< "$expected")"
	fail "-Recipe: each slot's prompt is the file's, the recipe's words, the slot's words, then -Words; the negative gains the recipe's"
fi

if [ "$status" -eq 0 ] && [ "$(jq -r .id "$manifest")" = winter_holiday ] \
	&& [ "$(jq -r .name "$manifest")" = "$(jq -r .name "$tools/skin_recipes/winter_holiday.json")" ] \
	&& [ "$(jq -r .name "$manifest")" = 'Winter holiday' ] \
	&& [ "$(jq '[.slots[] | select(type == "object") | select(.source | test("seed [0-9]+, .*recipe winter_holiday, own words: deep snow"))] | length' "$manifest")" -eq "$targets" ] \
	&& jq -e 'keys == ["id", "name", "slots"]' "$manifest" > /dev/null; then
	pass "-Recipe: the pack takes the recipe's id and shown name (#2787), and each slot's skin.json entry names the recipe beside its seed"
else
	output="$output"$'\n'"$(head -c 1500 "$manifest" 2> /dev/null || true)"
	fail "-Recipe: the pack takes the recipe's id and shown name (#2787), and each slot's skin.json entry names the recipe beside its seed"
fi

start_server named
run_bench named -Pack snowy -Recipe winter_holiday -Slot base_walls -Seed 5
if [ "$status" -eq 0 ] && [ "$(wc -l < "$log")" -eq 3 ] && [ -f "$out/snowy/skin.json" ] && [ ! -e "$out/winter_holiday" ] \
	&& head -n 1 "$log" | jq -e '.["2"].inputs.text | endswith("frost creeping in from the panel corners")' > /dev/null \
	&& jq -e '.slots["base_walls.albedo"].source | contains("seed 5") and contains("recipe winter_holiday")' "$out/snowy/skin.json" > /dev/null \
	&& [ "$(jq -r .name "$out/snowy/skin.json")" = snowy ]; then
	pass "-Pack with -Recipe: the pack takes the given id, shown by that id; -Slot and -Seed work as without a recipe"
else
	fail "-Pack with -Recipe: the pack takes the given id, shown by that id; -Slot and -Seed work as without a recipe"
fi

start_server unknown
run_bench unknown -Recipe summer
if [ "$status" -ne 0 ] && [ "$(wc -l <<< "$output")" -eq 1 ] \
	&& grep -qx 'Stopped: no recipe "summer"; the recipes are calm, future, high_vis, retro, winter_holiday' <<< "$output" && [ ! -s "$log" ]; then
	pass "unknown recipe: one plain line naming the recipes there are, before any job"
else
	fail "unknown recipe: one plain line naming the recipes there are, before any job"
fi

# #2197, #2198: future, retro, high_vis and calm each build a whole pack that passes make_skin's checks
# (the workbench stops when make_skin refuses the pack), with the recipe's prompts.
for recipe in future retro high_vis calm; do
	start_server "$recipe"
	run_bench "$recipe" -Recipe "$recipe" -Seed 3
	manifest="$out/$recipe/skin.json"
	expected="$(expected_prompts "$recipe" '' | while IFS= read -r line; do printf '%s\n%s\n%s\n' "$line" "$line" "$line"; done)"
	if [ "$status" -eq 0 ] && [ "$(wc -l < "$log")" -eq $((targets * 3)) ] && [ "$(sent_prompts)" = "$expected" ] \
		&& [ "$(jq -r .id "$manifest")" = "$recipe" ] \
		&& [ "$(jq -r .name "$manifest")" = "$(jq -r .name "$tools/skin_recipes/$recipe.json")" ] \
		&& [ "$(jq --arg r "recipe $recipe" '[.slots[] | select(type == "object") | select(.source | contains($r))] | length' "$manifest")" -eq "$targets" ] \
		&& [ "$(find "$out/${recipe}_images" -name '*.albedo.png' | wc -l)" -eq "$targets" ]; then
		pass "-Recipe $recipe: every slot's prompt carries the recipe, the pack has the recipe's name and passes make_skin's checks"
	else
		output="$output"$'\n'"$(head -c 1500 "$manifest" 2> /dev/null || true)"
		fail "-Recipe $recipe: every slot's prompt carries the recipe, the pack has the recipe's name and passes make_skin's checks"
	fi
done

# #2197, SKN-2: each new recipe says how hazards, pickups and robots stay readable,
# and retro's stripes stay broad: its negative bans fine stripes and pinstripes,
# a readability line says so, and no slot asks for thin or fine stripes.
output="$(python3 - "$tools/skin_recipes" <<'PY' 2>&1
import json, re, sys
folder = sys.argv[1]
bad = []
for recipe_id in ("future", "retro"):
	recipe = json.load(open("%s/%s.json" % (folder, recipe_id)))
	for group in ("hazards", "pickups", "robots"):
		if len(recipe["readability"].get(group, "").split()) < 8:
			bad.append("%s: readability for %s is not a sentence" % (recipe_id, group))
retro = json.load(open("%s/retro.json" % folder))
for word in ("fine stripes", "pinstripes"):
	if word not in retro["negative"]:
		bad.append("retro: the negative does not ban %s" % word)
if not any("stripe" in line and "broad" in line for line in retro["readability"].values()):
	bad.append("retro: no readability line keeps the stripes broad")
for slot, words in retro["slots"].items():
	if re.search(r"\b(thin|fine|narrow)\b[^,]*stripe", words):
		bad.append("retro: slot %s asks for thin stripes" % slot)
	if "stripe" in words and "broad" not in words:
		bad.append("retro: slot %s has stripes that are not broad" % slot)
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
	pass "future and retro: readability lines for hazards, pickups and robots; retro's stripes stay broad"
else
	fail "future and retro: readability lines for hazards, pickups and robots; retro's stripes stay broad"
fi

# DEV-10, SKN-5: standard library only, no key or address, and nothing in the game reads a recipe.
# skin_warning.py (#2452), the one sibling it imports, is held to the same.
output="$(grep -nE '^(import|from) ' "$tools/skin_recipes.py" | grep -vE '^[0-9]+:import (argparse|json|os|re|sys|skin_warning)( +# noqa: E402)?$' || true)"
output="$output$(grep -nE '^(import|from) ' "$tools/skin_warning.py" | grep -vE '^[0-9]+:import (colorsys|json|os|re)$' || true)"
output="$output$(grep -niE 'token|api[_-]?key|password|secret|https?://' "$tools/skin_recipes.py" "$tools/skin_warning.py" "$tools"/skin_recipes/*.json || true)"
output="$output$(grep -rln 'skin_recipes' "$tools/../game" || true)"
if [ -z "$output" ]; then
	pass "standard library only, no key or address, and nothing under game/ reads the recipes"
else
	fail "standard library only, no key or address, and nothing under game/ reads the recipes"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All skin recipe checks passed"
