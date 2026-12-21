#!/usr/bin/env bash
# Checks tools/ship_skin.py (#2759, SKN-1, SKN-3): a made pack is copied into the
# build's folder with skin.json, the PNGs it names and a keep import beside each
# PNG, and nothing else; a pack of an id already there, `default`, a pack with no
# picture, a missing PNG, an id that differs from the folder, and a filled slot
# without a licence or a generator (#2787) are refused.
# Usage: tools/test_ship_skin.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }

make_pack() {
	mkdir -p "$work/made/$1"
	printf '{"id": "%s", "name": "P", "slots": {"cockpit.albedo": {"file": "cockpit.albedo.png", "source": "s", "generator": "g", "licence": "l"}, "cockpit.normal": ""}}' "$2" > "$work/made/$1/skin.json"
	printf 'png' > "$work/made/$1/cockpit.albedo.png"
	printf 'x' > "$work/made/$1/stray.txt"
}

mkdir -p "$work/root"
make_pack good good
if python3 "$tools/ship_skin.py" "$work/made/good" --root "$work/root" > /dev/null; then
	files="$(cd "$work/root/good" && find . -type f | sort | tr '\n' ' ')"
	if [ "$files" = "./cockpit.albedo.png ./cockpit.albedo.png.import ./skin.json " ]; then
		pass "copies the named files only"
	else
		fail "copies the named files only: $files"
	fi
	if grep -qx 'importer="keep"' "$work/root/good/cockpit.albedo.png.import"; then
		pass "keep import beside the PNG"
	else
		fail "keep import beside the PNG"
	fi
else
	fail "ships a good pack"
fi

if python3 "$tools/ship_skin.py" "$work/made/good" --root "$work/root" > /dev/null; then
	fail "refuses an id already there"
else
	pass "refuses an id already there"
fi
if python3 "$tools/ship_skin.py" "$work/made/good" --root "$work/root" --replace > /dev/null; then
	pass "replaces with --replace"
else
	fail "replaces with --replace"
fi

make_pack default default
if python3 "$tools/ship_skin.py" "$work/made/default" --root "$work/root" > /dev/null; then
	fail "refuses default"
else
	pass "refuses default"
fi

make_pack other wrong
if python3 "$tools/ship_skin.py" "$work/made/other" --root "$work/root" > /dev/null; then
	fail "refuses an id unlike the folder"
else
	pass "refuses an id unlike the folder"
fi

make_pack gone gone
rm "$work/made/gone/cockpit.albedo.png"
if python3 "$tools/ship_skin.py" "$work/made/gone" --root "$work/root" > /dev/null; then
	fail "refuses a missing PNG"
else
	pass "refuses a missing PNG"
fi

mkdir -p "$work/made/bare"
printf '{"id": "bare", "name": "B", "slots": {"cockpit.albedo": ""}}' > "$work/made/bare/skin.json"
if python3 "$tools/ship_skin.py" "$work/made/bare" --root "$work/root" > /dev/null; then
	fail "refuses a pack with no picture"
else
	pass "refuses a pack with no picture"
fi

# #2787: a filled slot without a licence, or without a generator, is refused by
# its slot's name and nothing is copied into the build's folder.
for field in licence generator; do
	make_pack "no_$field" "no_$field"
	jq --arg f "$field" 'del(.slots["cockpit.albedo"][$f])' "$work/made/no_$field/skin.json" > "$work/skin.json"
	mv "$work/skin.json" "$work/made/no_$field/skin.json"
	status=0
	output="$(python3 "$tools/ship_skin.py" "$work/made/no_$field" --root "$work/root")" || status=$?
	if [ "$status" -ne 0 ] && grep -q 'cockpit.albedo: names no generator or licence' <<< "$output" \
		&& [ ! -e "$work/root/no_$field" ]; then
		pass "refuses a slot without a $field, naming the slot, and copies nothing"
	else
		fail "refuses a slot without a $field, naming the slot, and copies nothing: $output"
	fi
done

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed"
	exit 1
fi
