#!/usr/bin/env bash
# Checks tools/pull_checklist.ps1 (#1563) against a stub adb and a fixture
# headset folder, so no headset or Windows is needed: notes are pulled byte for
# byte and matched to their steps, a step without a note is unchanged, a note
# for an unknown step is listed at the end, a copy that is short or whose size
# cannot be read fails the pull (#2647), as do notes that cannot be listed
# (#2711), a stub whisper.cpp adds the text, and tbd marks (#2227) are reported
# and counted apart from open, a format 1 skip among them.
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
	cat "${report:-}" >&2 2>/dev/null || true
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

# Runs the script; extra PATH entries and environment come from the caller, as do
# the file names the stub adb cuts short (cut_file) or gives no size for (no_size)
# and the error it answers a listing with (list_error).
cut_file=""
no_size=""
list_error=""
run_pull() {
	local name="$1" devices="$2" extra_path="${3:-}" model_env="${4:-}"
	out="$work/$name"
	status=0
	output="$(PATH="$fixtures/bin${extra_path:+:$extra_path}:$PATH" \
		STUB_ADB_LOG="$work/$name.adb.log" \
		STUB_ADB_DEVICES="$devices" \
		STUB_GAME_DIR="$game" \
		STUB_ADB_FAIL="$cut_file" \
		STUB_ADB_NO_SIZE="$no_size" \
		STUB_ADB_LIST_ERROR="$list_error" \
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
	fail "report: the note a step names is listed under it with its length"
fi

if [ "$(line_after '(`map_place`): pass')" = '   - Spoken note: `g6_map_place_20261130T012000Z.wav` (3.0 s)' ]; then
	pass "report: a note the results do not name is matched to its step by file name"
else
	fail "report: a note the results do not name is matched to its step by file name"
fi

if grep -qxF '3. **Spend two minutes reading every station from the seat.** (`base_reading`): open' "$report" \
	&& [ -z "$(line_after '(`base_reading`): open')" ] \
	&& [ "$(line_after '(`base_stations`): fail, unclear')" = '3. **Spend two minutes reading every station from the seat.** (`base_reading`): open' ]; then
	pass "report: a step without a note is unchanged"
else
	fail "report: a step without a note is unchanged"
fi

unknown="$(sed -n '/^## Notes without a step$/,$p' "$report")"
if [ "$(grep -c 'Spoken note' <<< "$unknown")" -eq 2 ] \
	&& grep -qxF -- '- Spoken note: `g6_retired_step_20261129T100000Z.wav` (1.0 s)' <<< "$unknown" \
	&& grep -qxF -- '- Spoken note: `h7_base_room_20261129T090000Z.wav` (1.0 s)' <<< "$unknown" \
	&& [ "$(tail -n 1 "$report")" = '- Spoken note: `h7_base_room_20261129T090000Z.wav` (1.0 s)' ]; then
	pass "report: notes for an unknown step or another checklist are listed at the end"
else
	fail "report: notes for an unknown step or another checklist are listed at the end"
fi

if [ "$(line_after '(`voice_note`): open')" = '   - Spoken note: `g6_voice_note_20261130T012500Z.wav` (not found on the headset)' ]; then
	pass "report: a note the results name but the headset lacks is said to be missing"
else
	fail "report: a note the results name but the headset lacks is said to be missing"
fi

if ! grep -q '  > ' "$report" && grep -q 'listed only: no local transcriber found' "$report" \
	&& grep -q 'Passed 2, failed 1, TBD 0, open 2.' "$report"; then
	pass "report: without a transcriber the notes are only listed"
else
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
	fail "tbd: the pulled file carries tbd and the report counts it apart from open"
fi

jq '(.steps[] | select(.id == "base_reading")) += {"mark": "skip", "remark": "", "time": "2026-12-01T18:00:00Z", "preset": 1, "source": "page"}' \
	"$work/g6_format1.json" > "$results"
run_pull format1 "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && grep -qF '(`base_reading`): tbd' "$report" \
	&& grep -q 'Passed 2, failed 1, TBD 1, open 1.' "$report"; then
	pass "format 1: a saved skip reads as tbd, as the game loads it"
else
	fail "format 1: a saved skip reads as tbd, as the game loads it"
fi
cp "$work/g6_format1.json" "$results"

# A copy that is short or cannot be checked is no copy (#2647): `what` happened
# to `note`, which step `map_place` owns, and the script must say `reason`.
check_bad_note() {
	local what="$1" note="$2" reason="$3"
	if [ "$status" -ne 0 ] && grep -qF "files/meltdown_checklist_notes/$note" <<< "$output" \
		&& grep -qF "$reason" <<< "$output" && [ ! -e "$out/$note" ] \
		&& [ "$(find "$out" -name '*.wav' | wc -l)" -eq 3 ] \
		&& cmp -s "$notes/g6_base_room_20261130T011000Z.wav" "$out/g6_base_room_20261130T011000Z.wav" \
		&& grep -qF "$reason" <<< "$(grep -A9 -xF '## Notes that did not copy' "$report")"; then
		pass "$what: the note is named and deleted, the others are kept, and the script fails"
	else
		fail "$what: the note is named and deleted, the others are kept, and the script fails"
	fi
}

map_note="g6_map_place_20261130T012000Z.wav"
cut_file="$map_note"
run_pull cutnote "SERIAL1\tdevice\n"
check_bad_note "note cut short" "$map_note" "10 of $(wc -c < "$notes/$map_note") bytes arrived"
cut_file=""

no_size="$map_note"
run_pull nosize "SERIAL1\tdevice\n"
check_bad_note "note without a readable size" "$map_note" "size on the headset was not readable"
no_size=""

# The results name this one, so without care the report would call it missing.
voice_note="g6_voice_note_20261130T012500Z.wav"
make_wav "$notes/$voice_note" 1
cut_file="$voice_note"
run_pull cutnamed "SERIAL1\tdevice\n"
if [ "$status" -ne 0 ] && [ ! -e "$out/$voice_note" ] \
	&& [ "$(line_after '(`voice_note`): open')" = "   - Spoken note: \`$voice_note\` (could not be copied)" ]; then
	pass "report: a named note that did not copy is not called missing from the headset"
else
	fail "report: a named note that did not copy is not called missing from the headset"
fi
cut_file=""
rm "$notes/$voice_note"

# The results file follows the same rule, and nothing is reported from it.
check_bad_results() {
	if [ "$status" -ne 0 ] && grep -qF "$2" <<< "$output" && [ ! -e "$report" ] \
		&& [ ! -e "$out/meltdown_checklist_g6.json" ] \
		&& ! grep -q 'Mark at least one step' <<< "$output"; then
		pass "$1: the file is deleted and the script fails without a report"
	else
		fail "$1: the file is deleted and the script fails without a report"
	fi
}
cut_file="meltdown_checklist_g6.json"
run_pull cutresults "SERIAL1\tdevice\n"
check_bad_results "results cut short" "10 of $(wc -c < "$results") bytes arrived"
cut_file=""
no_size="meltdown_checklist_g6.json"
run_pull nosizeresults "SERIAL1\tdevice\n"
check_bad_results "results without a readable size" "size on the headset was not readable"
no_size=""

mv "$results" "$work/kept.json"
run_pull noresults "SERIAL1\tdevice\n"
if [ "$status" -ne 0 ] && [ ! -e "$out/meltdown_checklist_g6.json" ] \
	&& grep -q 'Mark at least one step' <<< "$output"; then
	pass "no results yet: the script fails and says to mark a step first"
else
	fail "no results yet: the script fails and says to mark a step first"
fi
mv "$work/kept.json" "$results"

run_pull nodevice ""
if [ "$status" -ne 0 ] && grep -q 'No headset on adb' <<< "$output"; then
	pass "no headset: the script stops and says so"
else
	fail "no headset: the script stops and says so"
fi

# Notes that could not be listed are not "no notes yet" (#2711), whatever adb says:
# run-as can also answer "No such file or directory", about its own folder.
check_not_listed() {
	list_error="$3"
	run_pull "$2" "SERIAL1\tdevice\n"
	list_error=""
	if [ "$status" -eq 1 ] && grep -qF "Could not list the spoken notes on SERIAL1: $3" <<< "$output" \
		&& cmp -s "$results" "$out/meltdown_checklist_g6.json" \
		&& grep -qF 'Passed 2, failed 1, TBD 0, open 2.' "$report" \
		&& grep -qxF -- "- $3" <<< "$(sed -n '/^## Notes not listed$/,$p' "$report")" \
		&& ! grep -qE 'Spoken notes: none|not found on the headset' "$report"; then
		pass "$1: the reason is named, the results are kept, the report says so, and the script fails"
	else
		fail "$1: the reason is named, the results are kept, the report says so, and the script fails"
	fi
}
check_not_listed "link lost while listing" lostlink "error: device offline"
check_not_listed "run-as refuses the listing" norunas \
	"run-as: couldn't stat /data/user/0: No such file or directory"

rm -rf "$notes"
run_pull nonotes "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && grep -q 'Spoken notes: none.' "$report" && ! grep -qE 'Notes (without a step|not listed)' "$report"; then
	pass "no notes folder: the results are still pulled and reported"
else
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
