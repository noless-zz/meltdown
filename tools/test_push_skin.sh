#!/usr/bin/env bash
# Checks tools/push_skin.ps1 (#1725, SKN-4) against a stub adb and a folder
# standing in for the headset's storage, so no headset or Windows is needed:
# the paths it builds (`files/meltdown_skins/<id>/<file>` under the app's data folder,
# Godot's `user://meltdown_skins/<id>`), a byte-for-byte copy, an earlier copy cleared,
# the manifest checked before adb is called, and the same device selection as
# pull_checklist.ps1. Needs pwsh, which GitHub's Ubuntu runners have.
# Usage: tools/test_push_skin.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixtures="$tools/fixtures/push_skin"
failures=0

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

# A pack folder `id` whose manifest says `manifest_id`, with a texture holding
# every byte value, so a text re-encoding would show.
make_pack() {
	local manifest_id="${2:-$1}" dir="$work/packs/$1"
	mkdir -p "$dir"
	printf '{"id": "%s", "name": "Test %s", "slots": {}}\n' "$manifest_id" "$1" > "$dir/skin.json"
	for i in $(seq 0 255); do printf '%b' "\\0$(printf '%03o' "$i")"; done > "$dir/albedo.png"
	echo "$dir"
}

# Runs the script on `pack`; extra arguments go to the script.
run_push() {
	local name="$1" devices="$2" pack="$3"
	shift 3
	game="$work/game-$name"
	mkdir -p "$game"
	log="$work/$name.adb.log"
	: > "$log"
	status=0
	output="$(PATH="$fixtures/bin:$PATH" \
		STUB_ADB_LOG="$log" \
		STUB_ADB_DEVICES="$devices" \
		STUB_GAME_DIR="$game" \
		pwsh -NoProfile -NonInteractive -File "$tools/push_skin.ps1" "$pack" "$@" 2>&1)" || status=$?
}

pack="$(make_pack rust)"
run_push plain "SERIAL1\tdevice\n" "$pack"
landed="$game/files/meltdown_skins/rust"
if [ "$status" -eq 0 ] && cmp -s "$pack/skin.json" "$landed/skin.json" && cmp -s "$pack/albedo.png" "$landed/albedo.png" \
	&& [ "$(find "$landed" -type f | wc -l)" -eq 2 ]; then
	pass "push: every file of the pack lands in files/meltdown_skins/<id> byte for byte"
else
	fail "push: every file of the pack lands in files/meltdown_skins/<id> byte for byte"
fi

if grep -qxF -- "-s SERIAL1 shell run-as io.github.nolesszz.meltdown rm -rf files/meltdown_skins/rust" "$log" \
	&& grep -qxF -- "-s SERIAL1 shell run-as io.github.nolesszz.meltdown mkdir -p files/meltdown_skins/rust" "$log" \
	&& grep -qxF -- "-s SERIAL1 shell run-as io.github.nolesszz.meltdown cp /data/local/tmp/meltdown_skin_push/albedo.png files/meltdown_skins/rust/albedo.png" "$log" \
	&& grep -qxF -- "-s SERIAL1 shell run-as io.github.nolesszz.meltdown cp /data/local/tmp/meltdown_skin_push/skin.json files/meltdown_skins/rust/skin.json" "$log" \
	&& grep -qxF -- "-s SERIAL1 shell rm -rf /data/local/tmp/meltdown_skin_push" "$log" \
	&& ! grep -q 'exec-in' "$log"; then
	pass "paths: the earlier copy is cleared and each file goes to files/meltdown_skins/rust/<file>"
else
	output="$output"$'\n'"$(cat "$log")"
	fail "paths: the earlier copy is cleared and each file goes to files/meltdown_skins/rust/<file>"
fi

if grep -qF 'user://meltdown_skins/rust (/data/data/io.github.nolesszz.meltdown/files/meltdown_skins/rust)' <<< "$output" \
	&& grep -qF 'SERIAL1' <<< "$output"; then
	pass "output: says where the pack went, as user:// and on the device"
else
	fail "output: says where the pack went, as user:// and on the device"
fi

mkdir -p "$work/game-again/files/meltdown_skins/rust"
echo "old" > "$work/game-again/files/meltdown_skins/rust/stale.png"
run_push again "SERIAL1\tdevice\n" "$pack"
if [ "$status" -eq 0 ] && [ ! -e "$game/files/meltdown_skins/rust/stale.png" ] && [ -f "$game/files/meltdown_skins/rust/albedo.png" ]; then
	pass "again: a file dropped from the pack does not linger on the headset"
else
	fail "again: a file dropped from the pack does not linger on the headset"
fi

nomanifest="$work/packs/bare"
mkdir -p "$nomanifest"
touch "$nomanifest/albedo.png"
run_push nomanifest "SERIAL1\tdevice\n" "$nomanifest"
if [ "$status" -ne 0 ] && grep -q 'No skin.json in' <<< "$output" && [ ! -s "$log" ]; then
	pass "manifest: a folder without skin.json is refused before adb is called"
else
	fail "manifest: a folder without skin.json is refused before adb is called"
fi

run_push mismatch "SERIAL1\tdevice\n" "$(make_pack moss other)"
if [ "$status" -ne 0 ] && grep -q 'must match' <<< "$output" && [ ! -s "$log" ]; then
	pass "manifest: an id that is not the folder's name is refused"
else
	fail "manifest: an id that is not the folder's name is refused"
fi

run_push builtin "SERIAL1\tdevice\n" "$(make_pack default)"
if [ "$status" -ne 0 ] && grep -q 'The build already has a pack "default"' <<< "$output" && [ ! -s "$log" ]; then
	pass "built in: a pack named after one in the build is not pushed"
else
	fail "built in: a pack named after one in the build is not pushed"
fi

run_push nodevice "" "$pack"
if [ "$status" -ne 0 ] && grep -q 'No headset on adb' <<< "$output"; then
	pass "no headset: the script stops and says so"
else
	fail "no headset: the script stops and says so"
fi

run_push twodevices "SERIAL1\tdevice\nSERIAL2\tdevice\n" "$pack"
if [ "$status" -ne 0 ] && grep -q 'name one with -Serial' <<< "$output"; then
	pass "two headsets: the script asks for -Serial"
else
	fail "two headsets: the script asks for -Serial"
fi

run_push serial "SERIAL1\tdevice\nSERIAL2\tdevice\n" "$pack" -Serial SERIAL2
if [ "$status" -eq 0 ] && grep -qF -- "-s SERIAL2 shell run-as io.github.nolesszz.meltdown cp /data/local/tmp/meltdown_skin_push/albedo.png files/meltdown_skins/rust/albedo.png" "$log"; then
	pass "two headsets: -Serial picks one"
else
	fail "two headsets: -Serial picks one"
fi

STUB_CP_PREFIX=BOM run_push changed "SERIAL1\tdevice\n" "$pack"
if [ "$status" -ne 0 ] && grep -qF 'arrived as 259 bytes of 256' <<< "$output"; then
	pass "changed on the way: a file whose size differs on the headset stops the push and says so (#2771)"
else
	fail "changed on the way: a file whose size differs on the headset stops the push and says so (#2771)"
fi

STUB_RUNAS_FAILS=1 run_push release "SERIAL1\tdevice\n" "$pack"
if [ "$status" -ne 0 ] && grep -q 'is a debug build installed' <<< "$output" && [ ! -e "$game/files/meltdown_skins" ]; then
	pass "release build: run-as failing stops the push with the reason"
else
	fail "release build: run-as failing stops the push with the reason"
fi

# DEV-10: no token, no network address and no web request in the script.
output="$(grep -niE 'token|https?:|www\.|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|Invoke-(WebRequest|RestMethod)|WebClient|Install-' \
	"$tools/push_skin.ps1" || true)"
if [ -z "$output" ]; then
	pass "DEV-10: no token, network address, download or install in the script"
else
	fail "DEV-10: no token, network address, download or install in the script"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All push_skin checks passed"
