#!/usr/bin/env bash
# Checks tools/pull_checklist.ps1 (#1563) against a stub adb and a fixture
# headset folder, so no headset or Windows is needed: notes are pulled byte for
# byte and matched to their steps, a step without a note is unchanged, a note
# for an unknown step is listed at the end, a stub whisper.cpp adds the text,
# and tbd marks (#2227) are reported and counted apart from open, a format 1
# skip among them.
# Needs pwsh, which GitHub's Ubuntu runners have.
# Usage: tools/test_pull_checklist.sh
#
# The expected report lines quote step ids and file names in Markdown backticks.
# shellcheck disable=SC2016
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixtures="$tools/fixtures/pull_checklist"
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

# Prints `value` as `bytes` little-endian bytes.
le() {
	local value="$1" bytes="$2" i
	for ((i = 0; i < bytes; i++)); do
		printf '%b' "\\0$(printf '%03o' $(((value >> (8 * i)) & 255)))"
	done
}

# Writes a WAV of `seconds` of silence at 8 kHz, 8-bit mono to `path`.
make_wav() {
	local path="$1" size=$(( $2 * 8000 ))
	{
		printf 'RIFF'; le $((36 + size)) 4; printf 'WAVE'
		printf 'fmt '; le 16 4; le 1 2; le 1 2; le 8000 4; le 8000 4; le 1 2; le 8 2
		printf 'data'; le "$size" 4
		head -c "$size" /dev/zero | tr '\0' '\200'
	} > "$path"
}

# The headset's storage: the fixture results, and notes made here so the
# repository holds no binary files.
game="$work/game"
cp -R "$fixtures/device" "$game"
notes="$game/files/meltdown_checklist_notes"
mkdir -p "$notes"
make_wav "$notes/g6_base_room_20261130T011000Z.wav" 2
make_wav "$notes/g6_map_place_20261130T012000Z.wav" 3
make_wav "$notes/g6_retired_step_20261129T100000Z.wav" 1
make_wav "$notes/h7_base_room_20261129T090000Z.wav" 1
echo "not a note" > "$notes/readme.txt"
model="$work/ggml-tiny.bin"
echo "stub model" > "$model"

# Runs the script; extra PATH entries and environment come from the caller.
run_pull() {
	local name="$1" devices="$2" extra_path="${3:-}" model_env="${4:-}"
	out="$work/$name"
	status=0
	output="$(PATH="$fixtures/bin${extra_path:+:$extra_path}:$PATH" \
		STUB_ADB_LOG="$work/$name.adb.log" \
		STUB_ADB_DEVICES="$devices" \
		STUB_GAME_DIR="$game" \
		MELTDOWN_WHISPER_MODEL="$model_env" \
		pwsh -NoProfile -NonInteractive -File "$tools/pull_checklist.ps1" -OutDir "$out" 2>&1)" || status=$?
	report="$out/g6.md"
}

# The line after the first line matching `pattern` in the report.
line_after() {
	grep -A1 -F -- "$1" "$report" | sed -n 2p
}

run_pull plain "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && [ -f "$report" ] \
	&& cmp -s "$game/files/meltdown_checklist_g6.json" "$out/meltdown_checklist_g6.json" \
	&& cmp -s "$notes/g6_base_room_20261130T011000Z.wav" "$out/g6_base_room_20261130T011000Z.wav" \
	&& cmp -s "$notes/h7_base_room_20261129T090000Z.wav" "$out/h7_base_room_20261129T090000Z.wav" \
	&& [ ! -e "$out/readme.txt" ] && [ "$(find "$out" -name '*.wav' | wc -l)" -eq 4 ]; then
	pass "pull: the results and every note file land in the results folder unchanged"
else
	fail "pull: the results and every note file land in the results folder unchanged"
fi

if [ "$(line_after '(`base_room`): pass')" = '   - Spoken note: `g6_base_room_20261130T011000Z.wav` (2.0 s)' ]; then
	pass "report: the note a step names is listed under it with its length"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: the note a step names is listed under it with its length"
fi

if [ "$(line_after '(`map_place`): pass')" = '   - Spoken note: `g6_map_place_20261130T012000Z.wav` (3.0 s)' ]; then
	pass "report: a note the results do not name is matched to its step by file name"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: a note the results do not name is matched to its step by file name"
fi

if grep -qxF '3. **Spend two minutes reading every station from the seat.** (`base_reading`): open' "$report" \
	&& [ -z "$(line_after '(`base_reading`): open')" ] \
	&& [ "$(line_after '(`base_stations`): fail, unclear')" = '3. **Spend two minutes reading every station from the seat.** (`base_reading`): open' ]; then
	pass "report: a step without a note is unchanged"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: a step without a note is unchanged"
fi

unknown="$(sed -n '/^## Notes without a step$/,$p' "$report")"
if [ "$(grep -c 'Spoken note' <<< "$unknown")" -eq 2 ] \
	&& grep -qxF -- '- Spoken note: `g6_retired_step_20261129T100000Z.wav` (1.0 s)' <<< "$unknown" \
	&& grep -qxF -- '- Spoken note: `h7_base_room_20261129T090000Z.wav` (1.0 s)' <<< "$unknown" \
	&& [ "$(tail -n 1 "$report")" = '- Spoken note: `h7_base_room_20261129T090000Z.wav` (1.0 s)' ]; then
	pass "report: notes for an unknown step or another checklist are listed at the end"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: notes for an unknown step or another checklist are listed at the end"
fi

if [ "$(line_after '(`voice_note`): open')" = '   - Spoken note: `g6_voice_note_20261130T012500Z.wav` (not found on the headset)' ]; then
	pass "report: a note the results name but the headset lacks is said to be missing"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: a note the results name but the headset lacks is said to be missing"
fi

if ! grep -q '  > ' "$report" && grep -q 'listed only: no local transcriber found' "$report" \
	&& grep -q 'Passed 2, failed 1, TBD 0, open 2.' "$report"; then
	pass "report: without a transcriber the notes are only listed"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: without a transcriber the notes are only listed"
fi

run_pull nomodel "SERIAL1\tdevice\n" "$fixtures/transcriber" ""
if [ "$status" -eq 0 ] && ! grep -q '  > ' "$report" && grep -q 'listed only' "$report"; then
	pass "transcriber: whisper-cli without a model file lists the notes only"
else
	fail "transcriber: whisper-cli without a model file lists the notes only"
fi

run_pull transcribed "SERIAL1\tdevice\n" "$fixtures/transcriber" "$model"
if [ "$status" -eq 0 ] \
	&& [ "$(grep -A2 -F '(`base_room`): pass' "$report" | sed -n 3p)" = '     > heard in g6_base_room_20261130T011000Z.wav' ] \
	&& grep -qxF '  > heard in g6_retired_step_20261129T100000Z.wav' "$report" \
	&& grep -q 'transcribed on this PC with whisper-cli (ggml-tiny.bin)' "$report"; then
	pass "transcriber: whisper-cli with a model adds each note's text under it"
else
	output="$output"$'\n'"$(cat "$report" 2>/dev/null || true)"
	fail "transcriber: whisper-cli with a model adds each note's text under it"
fi

# A format 2 file with two tbd marks, one with a remark; and the same file as
# format 1 would have held it, with skip, which reads as tbd (#2227).
results="$game/files/meltdown_checklist_g6.json"
cp "$results" "$work/g6_format1.json"
jq '.format = 2 | .counts = {"pass": 2, "fail": 1, "tbd": 2, "open": 0}
	| (.steps[] | select(.id == "base_reading")) += {"mark": "tbd", "remark": "unclear", "time": "2026-12-13T01:00:00Z", "preset": 1, "source": "page"}
	| (.steps[] | select(.id == "voice_note")) += {"mark": "tbd", "remark": "", "time": "2026-12-13T01:05:00Z", "preset": 2, "source": "page"}' \
	"$work/g6_format1.json" > "$results"
run_pull tbd "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && grep -qxF '3. **Spend two minutes reading every station from the seat.** (`base_reading`): tbd, unclear' "$report" \
	&& grep -qF '(`voice_note`): tbd' "$report" \
	&& grep -q 'Passed 2, failed 1, TBD 2, open 0.' "$report" \
	&& [ "$(jq -r '.steps[2].mark' "$out/meltdown_checklist_g6.json")" = "tbd" ]; then
	pass "tbd: the pulled file carries tbd and the report counts it apart from open"
else
	output="$output"$'\n'"$(cat "$report" 2>/dev/null || true)"
	fail "tbd: the pulled file carries tbd and the report counts it apart from open"
fi

jq '(.steps[] | select(.id == "base_reading")) += {"mark": "skip", "remark": "", "time": "2026-12-01T18:00:00Z", "preset": 1, "source": "page"}' \
	"$work/g6_format1.json" > "$results"
run_pull format1 "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && grep -qF '(`base_reading`): tbd' "$report" \
	&& grep -q 'Passed 2, failed 1, TBD 1, open 1.' "$report"; then
	pass "format 1: a saved skip reads as tbd, as the game loads it"
else
	output="$output"$'\n'"$(cat "$report" 2>/dev/null || true)"
	fail "format 1: a saved skip reads as tbd, as the game loads it"
fi
cp "$work/g6_format1.json" "$results"

run_pull nodevice ""
if [ "$status" -ne 0 ] && grep -q 'No headset on adb' <<< "$output"; then
	pass "no headset: the script stops and says so"
else
	fail "no headset: the script stops and says so"
fi

rm -rf "$notes"
run_pull nonotes "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && grep -q 'Spoken notes: none.' "$report" && ! grep -q 'Notes without a step' "$report"; then
	pass "no notes folder: the results are still pulled and reported"
else
	output="$output"$'\n'"$(cat "$report" 2>/dev/null || true)"
	fail "no notes folder: the results are still pulled and reported"
fi

# DEV-10: no token, no network address and no web request in either script.
output="$(grep -niE 'token|https?:|www\.|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|Invoke-(WebRequest|RestMethod)|WebClient|Install-' \
	"$tools/pull_checklist.ps1" "$tools/checklist_report.ps1" || true)"
if [ -z "$output" ]; then
	pass "DEV-10: no token, network address, download or install in the scripts"
else
	fail "DEV-10: no token, network address, download or install in the scripts"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All pull_checklist checks passed"
