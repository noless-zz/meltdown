# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out) and $work come from
# test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, write_log, pass and
# fail it uses (#2533): the pictures the steps saved in the game's storage,
# files/acceptance/<folder>/*.png, are copied byte for byte to
# <OutDir>/pictures/<folder>/ with the same names, the table names each step's
# pictures, and a run that saved none, or a picture that cannot be copied, does
# not fail the run.

# A PNG signature followed by every byte value, so a copy that went through text
# (line endings, a zero byte, high bytes) does not compare equal.
write_png() {
	python3 -c 'import sys; sys.stdout.buffer.write(b"\x89PNG\r\n\x1a\n" + bytes(range(256)) + sys.argv[1].encode())' "$1" > "$2"
}

pictures="$work/pictures-files"
mkdir -p "$pictures/m1" "$pictures/m6" "$pictures/station_signs"
# A suite the log does not hold, whose step ids share a start: the longest one names the picture.
echo '{"suite": "m6", "passed": true, "steps": [{"id": "wall", "result": "pass"}, {"id": "wall_centres", "result": "pass"}]}' \
	> "$pictures/m6-2c68c89.json"
write_png flight "$pictures/m1/basic_flight_600.png"
write_png budget "$pictures/m1/frame_budget_end.png"
echo "not a picture" > "$pictures/m1/notes.txt"
write_png centres "$pictures/m6/wall_centres_left.png"
write_png wall "$pictures/m6/wall_end.png"
# A check's own folder: named by a step of any suite, or by none.
write_png sign "$pictures/station_signs/basic_flight_sign.png"
write_png nobody "$pictures/station_signs/nobody_here.png"
GAME_FILES="$pictures" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
same=1
for picture in m1/basic_flight_600.png m1/frame_budget_end.png m6/wall_centres_left.png m6/wall_end.png \
	station_signs/basic_flight_sign.png station_signs/nobody_here.png; do
	cmp -s "$pictures/$picture" "$out/pictures/$picture" || same=0
done
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] && [ "$same" -eq 1 ] \
	&& [ ! -e "$out/pictures/m1/notes.txt" ] \
	&& grep -qF "| m1 | basic_flight | pass pictures: pictures/m1/basic_flight_600.png, pictures/station_signs/basic_flight_sign.png |" <<< "$output" \
	&& grep -qF "| m1 | frame_budget | pass: 90.0 Hz, 2700 frames: p99 11.40 ms pictures: pictures/m1/frame_budget_end.png |" <<< "$output" \
	&& grep -qF "| m6 | wall | pass pictures: pictures/m6/wall_end.png |" <<< "$output" \
	&& grep -qF "| m6 | wall_centres | pass pictures: pictures/m6/wall_centres_left.png |" <<< "$output" \
	&& grep -q "Pictures: 6 copied from the headset to .*pictures\." <<< "$output" \
	&& grep -qF "Pictures no step names: pictures/station_signs/nobody_here.png." <<< "$output" \
	&& grep -qF '"pictures/m1/basic_flight_600.png"' "$out/result.json"; then
	pass "pictures: every step's .png copied byte for byte with its name, and named in its row"
else
	fail "pictures: every step's .png copied byte for byte with its name, and named in its row"
fi

# A picture that comes back as something else is a warning; the run keeps its verdict.
broken="$work/pictures-broken"
mkdir -p "$broken/m1"
echo "not a png" > "$broken/m1/basic_flight_1.png"
write_png good "$broken/m1/basic_flight_2.png"
GAME_FILES="$broken" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] \
	&& [ ! -e "$out/pictures/m1/basic_flight_1.png" ] && cmp -s "$broken/m1/basic_flight_2.png" "$out/pictures/m1/basic_flight_2.png" \
	&& grep -qF "Warning: picture m1/basic_flight_1.png could not be copied from the headset (what came back is not a PNG)" <<< "$output" \
	&& grep -qF "| m1 | basic_flight | pass pictures: pictures/m1/basic_flight_2.png |" <<< "$output"; then
	pass "pictures: one that cannot be copied is a warning, not a failed run"
else
	fail "pictures: one that cannot be copied is a warning, not a failed run"
fi

# No picture folder at all, or an empty one: nothing to copy and nothing said.
empty="$work/pictures-empty"
mkdir -p "$empty/m1"
for files in "" "$empty"; do
	what="no folder"
	if [ -n "$files" ]; then
		what="an empty folder"
	fi
	GAME_FILES="$files" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
	if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] && [ ! -e "$out/pictures" ] \
		&& ! grep -qi "picture" <<< "$output" \
		&& grep -qF "| m1 | basic_flight | pass |" <<< "$output"; then
		pass "pictures: a run that saved none ($what) passes with nothing said"
	else
		fail "pictures: a run that saved none ($what) passes with nothing said"
	fi
done
