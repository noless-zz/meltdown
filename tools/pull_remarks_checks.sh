# shellcheck shell=bash
# Sourced by tools/test_pull_remarks.sh, whose pass, fail, $work, $tools and
# $fixtures it uses (#2549). Runs tools/pull_remarks.ps1 against the stub adb
# and a copy of the fixture headset folder: every clip and picture lands byte
# for byte in one dated folder with remarks.md, a second pull takes nothing
# again, a copy that is short or whose size cannot be read is retried and blocks
# -Clear, and -Clear empties the headset after a good pull.
#
# The expected report lines quote file names in Markdown backticks.
# shellcheck disable=SC2016,SC2154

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

# Writes a file that starts as a PNG does, with bytes no text encoding keeps.
make_png() {
	{
		printf '\211PNG\r\n\032\n'
		printf '%b' '\000\377\015\012\200'
		echo "$1"
	} > "$2"
}

# The headset's storage: the fixture list, and clips and pictures made here so
# the repository holds no binary files.
game="$work/game"
cp -R "$fixtures/device" "$game"
remarks="$game/files/meltdown_remarks"
make_wav "$remarks/remark_001_20261217T231500Z.wav" 2
make_png one "$remarks/remark_001_20261217T231500Z.png"
make_wav "$remarks/remark_002_20261217T231742Z.wav" 3
make_png two "$remarks/remark_002_20261217T231742Z.png"
make_png three "$remarks/remark_003_20261217T232010Z.png"
make_wav "$remarks/remark_004_20261217T232200Z.wav" 1
cp -R "$remarks" "$work/original"
root="$work/pulls"

# Runs the script with the stub adb; extra arguments go to the script.
run_pull() {
	local name="$1" devices="$2"
	shift 2
	status=0
	output="$(PATH="$fixtures/bin:$PATH" \
		STUB_ADB_LOG="$work/$name.adb.log" \
		STUB_ADB_DEVICES="$devices" \
		STUB_GAME_DIR="$game" \
		pwsh -NoProfile -NonInteractive -File "$tools/pull_remarks.ps1" -Root "$root" "$@" 2>&1)" || status=$?
}

# The newest dated pull folder, or "".
latest() {
	find "$root" -mindepth 1 -maxdepth 1 -type d -name '2*' | sort | tail -n 1
}

pulls() {
	find "$root" -mindepth 1 -maxdepth 1 -type d -name '2*' | wc -l
}

run_pull first "SERIAL1\tdevice\n"
out="$(latest)"
report="$out/remarks.md"
same=1
for file in "$work"/original/*; do
	cmp -s "$file" "$out/$(basename "$file")" || same=0
done
if [ "$status" -eq 0 ] && [ "$(pulls)" -eq 1 ] && [ "$same" -eq 1 ] && [ -f "$report" ] \
	&& [ "$(find "$out" -name '*.wav' | wc -l)" -eq 3 ] && [ "$(find "$out" -name '*.png' | wc -l)" -eq 3 ]; then
	pass "pull: every clip, picture and the list land in one dated folder unchanged"
else
	fail "pull: every clip, picture and the list land in one dated folder unchanged"
fi

first="$(sed -n '/^## 1\. /,/^## 2\. /p' "$report" 2>/dev/null || true)"
if grep -qxF -- '- Made: 2026-12-17T23:15:00Z' <<< "$first" \
	&& grep -qxF -- '- Place: mine; level 2 of 5, rolled; at (12.3, -4.0, 55.1) m' <<< "$first" \
	&& grep -qxF -- '- Run time: 2:05.3 (tick 7518)' <<< "$first" \
	&& grep -qxF -- '- Seed: 9007199254740993' <<< "$first" \
	&& grep -qxF -- '- Build: 2c68c89' <<< "$first" \
	&& grep -qxF -- '- Clip: `remark_001_20261217T231500Z.wav` (2.0 s)' <<< "$first" \
	&& grep -qxF -- '- Picture: `remark_001_20261217T231500Z.png`' <<< "$first" \
	&& grep -qxF -- '![What he saw at remark 1](remark_001_20261217T231500Z.png)' <<< "$first"; then
	pass "report: a remark lists its place, run time, build, clip with length and picture"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: a remark lists its place, run time, build, clip with length and picture"
fi

if grep -qxF -- '- Seed: 42; co-op' "$report" && grep -qxF -- '- Run time: 0:07.0 (tick 420)' "$report" \
	&& grep -qxF -- '- Clip: none (no microphone permission)' "$report" \
	&& grep -qxF -- '- Build: unknown' "$report" \
	&& grep -q '3 new remark(s); 0 pulled before' "$report"; then
	pass "report: a remark without a clip says why, and co-op is shown"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: a remark without a clip says why, and co-op is shown"
fi

if [ "$(sed -n '/^## Files without a remark$/,$p' "$report" | tail -n 1)" = '- `remark_004_20261217T232200Z.wav` (1.0 s)' ]; then
	pass "report: a clip no record names is copied and listed at the end"
else
	output="$(cat "$report" 2>/dev/null || true)"
	fail "report: a clip no record names is copied and listed at the end"
fi

sleep 1
run_pull again "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && [ "$(pulls)" -eq 1 ] && grep -q 'No new remarks' <<< "$output"; then
	pass "again: remarks pulled before are not pulled twice"
else
	fail "again: remarks pulled before are not pulled twice"
fi
if grep 'exec-out' "$work/again.adb.log" | grep -qv 'remarks.json'; then
	output="$(cat "$work/again.adb.log")"
	fail "again: no clip or picture is copied a second time"
else
	pass "again: no clip or picture is copied a second time"
fi

# A new remark on the headset, whose picture copy drops; with -Clear. adb exits 0
# on a dropped copy, so only the byte count tells.
jq '.remarks += [.remarks[0] | .time = "2026-12-18T00:05:00Z"
	| .clip = "remark_005_20261218T000500Z.wav" | .picture = "remark_005_20261218T000500Z.png" | .place = "end"]' \
	"$remarks/remarks.json" > "$work/list.json" && mv "$work/list.json" "$remarks/remarks.json"
make_wav "$remarks/remark_005_20261218T000500Z.wav" 4
make_png five "$remarks/remark_005_20261218T000500Z.png"
cp "$remarks/remark_005_20261218T000500Z.png" "$work/five.png"
sleep 1
STUB_ADB_FAIL=remark_005_20261218T000500Z.png run_pull dropped "SERIAL1\tdevice\n" -Clear
out="$(latest)"
if [ "$status" -ne 0 ] && [ "$(pulls)" -eq 2 ] && grep -qF '`remark_005_20261218T000500Z.png` (could not be copied)' "$out/remarks.md" \
	&& [ ! -e "$out/remark_005_20261218T000500Z.png" ] && grep -q '1 new remark(s); 3 pulled before' "$out/remarks.md" \
	&& [ -f "$remarks/remark_005_20261218T000500Z.png" ] && [ -f "$remarks/remark_001_20261217T231500Z.wav" ] \
	&& grep -q 'remark_005_20261218T000500Z.png: 10 of [0-9]* bytes arrived' "$out/remarks.md" \
	&& ! grep -q '000500Z' "$root/pulled.txt" \
	&& ! grep -q ' rm ' "$work/dropped.adb.log" && grep -q 'Not cleared' <<< "$output"; then
	pass "drop: a short copy is reported, not remembered, and -Clear leaves the headset as it was"
else
	output="$output"$'\n'"$(cat "$out/remarks.md" 2>/dev/null || true)"
	fail "drop: a short copy is reported, not remembered, and -Clear leaves the headset as it was"
fi

sleep 1
STUB_ADB_NO_SIZE=remark_005_20261218T000500Z.wav run_pull nosize "SERIAL1\tdevice\n" -Clear
out="$(latest)"
if [ "$status" -ne 0 ] && [ "$(pulls)" -eq 3 ] && grep -qF '`remark_005_20261218T000500Z.wav` (could not be copied)' "$out/remarks.md" \
	&& [ ! -e "$out/remark_005_20261218T000500Z.wav" ] && ! grep -q '000500Z' "$root/pulled.txt" \
	&& ! grep -q ' rm ' "$work/nosize.adb.log" && grep -q 'Not cleared' <<< "$output"; then
	pass "size: a copy whose size on the headset cannot be read counts as failed"
else
	output="$output"$'\n'"$(cat "$out/remarks.md" 2>/dev/null || true)"
	fail "size: a copy whose size on the headset cannot be read counts as failed"
fi

sleep 1
run_pull cleared "SERIAL1\tdevice\n" -Clear
out="$(latest)"
if [ "$status" -eq 0 ] && [ "$(pulls)" -eq 4 ] && grep -q '1 new remark(s); 3 pulled before' "$out/remarks.md" \
	&& cmp -s "$work/five.png" "$out/remark_005_20261218T000500Z.png"; then
	pass "retry: the remark whose copy failed is pulled by the next pull"
else
	output="$output"$'\n'"$(cat "$out/remarks.md" 2>/dev/null || true)"
	fail "retry: the remark whose copy failed is pulled by the next pull"
fi
if grep -q 'Cleared 9 file(s)' <<< "$output" && [ -z "$(ls -A "$remarks")" ]; then
	pass "clear: after a good pull the headset keeps no remark files or list"
else
	output="$output"$'\n'"$(ls -A "$remarks")"
	fail "clear: after a good pull the headset keeps no remark files or list"
fi

rm -rf "$remarks"
run_pull none "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && grep -q 'No remarks on SERIAL1 yet' <<< "$output" && [ "$(pulls)" -eq 4 ]; then
	pass "no remarks folder: the script says so and makes no folder"
else
	fail "no remarks folder: the script says so and makes no folder"
fi

STUB_ADB_NOT_INSTALLED=1 run_pull notinstalled "SERIAL1\tdevice\n"
if [ "$status" -ne 0 ] && grep -q 'unknown package' <<< "$output" && ! grep -q 'No remarks' <<< "$output"; then
	pass "unreadable folder: the script says what adb answered, not that there are no remarks"
else
	fail "unreadable folder: the script says what adb answered, not that there are no remarks"
fi

run_pull nodevice ""
if [ "$status" -ne 0 ] && grep -q 'No headset on adb' <<< "$output"; then
	pass "no headset: the script stops and says so"
else
	fail "no headset: the script stops and says so"
fi

# DEV-10: no token, no network address and no web request in the script.
output="$(grep -niE 'token|https?:|www\.|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|Invoke-(WebRequest|RestMethod)|WebClient|Install-' \
	"$tools/pull_remarks.ps1" || true)"
if [ -z "$output" ]; then
	pass "DEV-10: no token, network address, download or install in the script"
else
	fail "DEV-10: no token, network address, download or install in the script"
fi
