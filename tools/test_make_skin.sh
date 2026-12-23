#!/usr/bin/env bash
# Checks tools/make_skin.ps1 and its helper tools/make_skin.py (#1727, SKN-5,
# SKN-3) on fixture images, so no Windows or image model is needed: a good set
# becomes a pack identical to game/tests/fixtures/skins/made (which a Godot unit
# test loads with SkinPack.load_dir), a set that does not tile and a set over the
# texture budget are refused with the reason and write nothing; a shipped recipe
# pack is made again under its id and named after its recipe (#2787), as the help for
# -Name says (#2875). The fixture
# slot lists are the game's targets at 16 and 8 pixels, so the test stays fast.
# PNGs go through Git LFS and this job checks out pointers only, so the input
# images are drawn here (fixtures/make_skin/draw.py) and a made PNG is compared
# with the pointer's SHA-256 when the expected file is a pointer.
# Needs pwsh, python3 and sha256sum, all on GitHub's Ubuntu runners.
# Usage: tools/test_make_skin.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixtures="$tools/fixtures/make_skin"
expected="$tools/../game/tests/fixtures/skins/made"
failures=0

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

python3 "$fixtures/draw.py" "$work/images"

# Whether `made` holds the same bytes as the committed `expected`, which may
# be a Git LFS pointer ("oid sha256:<hash>") instead of the PNG itself.
same_as_committed() {
	local expected="$1" made="$2" oid
	if LC_ALL=C grep -aqF 'version https://git-lfs.github.com/spec/' < <(head -c 40 "$expected"); then
		oid="$(sed -n 's/^oid sha256:\([0-9a-f]*\)$/\1/p' "$expected")"
		[ -n "$oid" ] && [ "$(sha256sum "$made" | cut -d' ' -f1)" = "$oid" ]
	else
		cmp -s "$expected" "$made"
	fi
}

# Whether folder `made` holds exactly the files of `expected`, each the same.
same_pack() {
	local expected="$1" made="$2" file
	[ "$(cd "$expected" && find . -type f | sort)" = "$(cd "$made" && find . -type f | sort)" ] || return 1
	for file in "$expected"/*; do
		same_as_committed "$file" "$made/$(basename "$file")" || return 1
	done
}

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# Runs the script on images folder `images` as pack `id` into $work/<name>;
# extra arguments go to the script.
run_make() {
	local name="$1" images="$2" id="$3"
	shift 3
	out="$work/$name"
	mkdir -p "$out"
	status=0
	output="$(pwsh -NoProfile -NonInteractive -File "$tools/make_skin.ps1" "$images" "$id" \
		-Name 'Made by the pack script' \
		-Source 'tileable waves drawn for the pack script test (#1727)' \
		-Generator 'tools/make_skin.py fixtures, no image model' \
		-Licence 'CC0-1.0' \
		-OutDir "$out" "$@" 2>&1)" || status=$?
}

run_make good "$work/images/good" made -Slots "$fixtures/slots.json"
if [ "$status" -eq 0 ] && same_pack "$expected" "$out/made"; then
	pass "good set: the pack matches the fixture the Godot test loads, byte for byte"
else
	output="$output"$'\n'"$(cd "$out" && find . -type f -exec sha256sum {} + 2>&1 || true)"
	fail "good set: the pack matches the fixture the Godot test loads, byte for byte"
fi

if [ "$status" -eq 0 ] && grep -q 'cockpit.albedo.png: 32x24 -> 8x8' <<< "$output" \
	&& grep -q 'mine_wall_rock.albedo.png: 24x24 -> 16x16' <<< "$output"; then
	pass "good set: each image is resized to its target's texture_px, a non-square one too"
else
	fail "good set: each image is resized to its target's texture_px, a non-square one too"
fi

manifest="$out/made/skin.json"
if [ "$status" -eq 0 ] \
	&& [ "$(jq -r '.id' "$manifest")" = made ] \
	&& [ "$(jq -r '.name' "$manifest")" = 'Made by the pack script' ] \
	&& [ "$(jq -r '.slots["mine_wall_rock.albedo"].generator' "$manifest")" = 'tools/make_skin.py fixtures, no image model' ] \
	&& [ "$(jq -r '.slots["mine_wall_rock.albedo"].licence' "$manifest")" = 'CC0-1.0' ] \
	&& jq -e '.slots["mine_wall_rock.albedo"].source | contains("#1727")' "$manifest" > /dev/null \
	&& [ "$(jq -r '.slots["mine_wall_rock.normal"]' "$manifest")" = '' ] \
	&& [ "$(jq '.slots | length' "$manifest")" -eq "$(jq '[.targets[].textures[]] | length' "$tools/../game/data/skins/slots.json")" ]; then
	pass "manifest: id, name and every slot, filled ones naming source, generator and licence"
else
	fail "manifest: id, name and every slot, filled ones naming source, generator and licence"
fi

run_make seam "$work/images/seam" seamy -Slots "$fixtures/slots.json"
if [ "$status" -ne 0 ] && grep -q 'mine_wall_rock.albedo.png does not tile' <<< "$output" \
	&& ! grep -q 'cockpit.albedo.png does not tile' <<< "$output" \
	&& [ -z "$(ls -A "$out")" ]; then
	pass "seam: an image that does not tile is refused by name and nothing is written"
else
	fail "seam: an image that does not tile is refused by name and nothing is written"
fi

run_make budget "$work/images/good" heavy -Slots "$fixtures/slots_small_budget.json"
if [ "$status" -ne 0 ] && grep -q 'over the budget of 2000' <<< "$output" && [ -z "$(ls -A "$out")" ]; then
	pass "budget: a pack over max_pack_bytes is refused and nothing is written"
else
	fail "budget: a pack over max_pack_bytes is refused and nothing is written"
fi

run_make builtin "$work/images/good" default -Slots "$fixtures/slots.json"
if [ "$status" -ne 0 ] && grep -q 'the build already has a pack "default"' <<< "$output" && [ -z "$(ls -A "$out")" ]; then
	pass "id: a pack named after one in the build is refused"
else
	fail "id: a pack named after one in the build is refused"
fi

# #2787, #2771: a pack whose id already ships in the build (here every recipe pack in
# game/data/skins) can be made again, and without -Name it takes its recipe's name;
# an id with no recipe is shown by the id. `default` stays refused (above).
for shipped in "$tools"/skin_recipes/*.json; do
	id="$(basename "$shipped" .json)"
	want="$(jq -r .name "$shipped")"
	out="$work/again-$id"
	mkdir -p "$out"
	status=0
	output="$(python3 "$tools/make_skin.py" "$work/images/good" "$id" --slots "$fixtures/slots.json" \
		--source 'remade for test_make_skin.sh (#2787)' --generator 'fixtures, no image model' \
		--licence 'CC0-1.0' --out "$out" 2>&1)" || status=$?
	if [ "$status" -eq 0 ] && [ -d "$tools/../game/data/skins/$id" ] \
		&& [ "$(jq -r .id "$out/$id/skin.json")" = "$id" ] \
		&& [ "$(jq -r .name "$out/$id/skin.json")" = "$want" ] && [ "$want" != "$id" ]; then
		pass "shipped id $id: made again, shown as \"$want\", the recipe's name"
	else
		fail "shipped id $id: made again, shown as \"$want\", the recipe's name"
	fi
done
out="$work/norecipe"
mkdir -p "$out"
status=0
output="$(python3 "$tools/make_skin.py" "$work/images/good" rusty_rock --slots "$fixtures/slots.json" \
	--source 'made for test_make_skin.sh (#2787)' --generator 'fixtures, no image model' \
	--licence 'CC0-1.0' --out "$out" 2>&1)" || status=$?
if [ "$status" -eq 0 ] && [ "$(jq -r .name "$out/rusty_rock/skin.json")" = rusty_rock ]; then
	pass "an id with no recipe and no -Name is shown by its id"
else
	fail "an id with no recipe and no -Name is shown by its id"
fi

# #2875: the two cases above are what the script's own help promises for -Name.
# shellcheck disable=SC2016 # PowerShell expands $env:SCRIPT, not bash
output="$(SCRIPT="$tools/make_skin.ps1" pwsh -NoProfile -NonInteractive -Command \
	'(Get-Help $env:SCRIPT -Parameter Name).description.Text' 2>&1 | tr -s '[:space:]' ' ')" || true
if grep -qF 'When left out, the name of the recipe with the same id' <<< "$output" \
	&& grep -qF 'or the id when there is no such recipe' <<< "$output"; then
	pass "help: -Name says the recipe's name, or the id with no recipe"
else
	fail "help: -Name says the recipe's name, or the id with no recipe"
fi

odd="$work/odd-images"
mkdir -p "$odd"
cp "$work/images/good/cockpit.albedo.png" "$odd/cockpit.albedo.png"
cp "$work/images/good/cockpit.albedo.png" "$odd/cockpit.albdo.png"
printf 'not a jpeg' > "$odd/ship_hull.albedo.jpg"
run_make odd "$odd" odd -Slots "$fixtures/slots.json"
if [ "$status" -ne 0 ] && grep -q 'cockpit.albdo.png: not a slot name' <<< "$output" \
	&& grep -q 'ship_hull.albedo.jpg: save it as PNG' <<< "$output" && [ -z "$(ls -A "$out")" ]; then
	pass "names: a misspelt slot and a non-PNG image are refused by name"
else
	fail "names: a misspelt slot and a non-PNG image are refused by name"
fi

# The shipped slot list: the default sizes a full pack is made at fit the budget
# (the Godot test checks the same with the game's own count).
output="$(python3 - "$tools/../game/data/skins/slots.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
total = sum(t["texture_px"] ** 2 * 16 // 3 * len(t["textures"]) for t in data["targets"].values())
print(total, data["max_pack_bytes"])
sys.exit(0 if total <= data["max_pack_bytes"] else 1)
PY
)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
	pass "shipped list: a pack filling every slot at texture_px fits max_pack_bytes"
else
	fail "shipped list: a pack filling every slot at texture_px fits max_pack_bytes"
fi

# DEV-10: no token, no network address and no web request in the scripts.
output="$(grep -niE 'token|https?:|www\.|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|Invoke-(WebRequest|RestMethod)|WebClient|urllib|http\.client|socket|requests' \
	"$tools/make_skin.ps1" "$tools/make_skin.py" "$tools/skin_png.py" || true)"
if [ -z "$output" ]; then
	pass "DEV-10: no token, network address or web request in the scripts"
else
	fail "DEV-10: no token, network address or web request in the scripts"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All make_skin checks passed"
