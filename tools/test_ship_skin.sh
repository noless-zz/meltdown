#!/usr/bin/env bash
# Checks tools/ship_skin.py (#2759, SKN-1, SKN-3): a made pack is copied into the
# build's folder with skin.json, the PNGs it names and a keep import beside each
# PNG, and nothing else; a pack of an id already there, `default`, a pack with no
# picture, a missing PNG or an id that differs from the folder is refused.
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
	files="$(cd "$work/root/good" && ls | tr '\n' ' ')"
	[ "$files" = "cockpit.albedo.png cockpit.albedo.png.import skin.json " ] && pass "copies the named files only" || fail "copies the named files only: $files"
	grep -qx 'importer="keep"' "$work/root/good/cockpit.albedo.png.import" && pass "keep import beside the PNG" || fail "keep import beside the PNG"
else
	fail "ships a good pack"
fi

python3 "$tools/ship_skin.py" "$work/made/good" --root "$work/root" > /dev/null && fail "refuses an id already there" || pass "refuses an id already there"
python3 "$tools/ship_skin.py" "$work/made/good" --root "$work/root" --replace > /dev/null && pass "replaces with --replace" || fail "replaces with --replace"

make_pack default default
python3 "$tools/ship_skin.py" "$work/made/default" --root "$work/root" > /dev/null && fail "refuses default" || pass "refuses default"

make_pack other wrong
python3 "$tools/ship_skin.py" "$work/made/other" --root "$work/root" > /dev/null && fail "refuses an id unlike the folder" || pass "refuses an id unlike the folder"

make_pack gone gone
rm "$work/made/gone/cockpit.albedo.png"
python3 "$tools/ship_skin.py" "$work/made/gone" --root "$work/root" > /dev/null && fail "refuses a missing PNG" || pass "refuses a missing PNG"

mkdir -p "$work/made/bare"
printf '{"id": "bare", "name": "B", "slots": {"cockpit.albedo": ""}}' > "$work/made/bare/skin.json"
python3 "$tools/ship_skin.py" "$work/made/bare" --root "$work/root" > /dev/null && fail "refuses a pack with no picture" || pass "refuses a pack with no picture"

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed"
	exit 1
fi
