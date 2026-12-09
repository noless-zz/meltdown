# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out, $log, $tmp) and $work come
# from test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, write_log, status_of, pass
# and fail it uses (moved out of it, #2028): no headset, a bad checksum, and the build check and APK cache (#1437).

# No headset: a clean skip that says why.
run_headset "" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && grep -q "No headset is connected" <<< "$output" \
	&& [ "$(status_of "$out")" = "skipped" ] && ! grep -q "install" <<< "$log"; then
	pass "no headset: skipped with exit 0 and nothing installed"
else
	fail "no headset: skipped with exit 0 and nothing installed"
fi

# A checksum mismatch installs nothing.
BAD_CHECKSUM=1 run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 1 ] && grep -q "Checksum mismatch" <<< "$output" && ! grep -q "install" <<< "$log"; then
	pass "checksum mismatch: fails and installs nothing"
else
	fail "checksum mismatch: fails and installs nothing"
fi

# #1437: the checksum of the fixture APK run_headset writes, and a different one.
fixture_sha="$(printf '%s\n' "Not a real APK: a fixture for tools/test_device_acceptance.sh." | sha256sum | cut -d' ' -f1)"
other_sha="1111111111111111111111111111111111111111111111111111111111111111"
passing_log="$(write_log pass 'Meltdown: acceptance: exit 0')"

# #1437: the headset already holds the release's build: no copy, no install,
# one line saying so, and the suite still runs.
HEADSET_SHA="$fixture_sha" run_headset "SERIAL1\tdevice\n" "$passing_log"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] \
	&& grep -qxF "Headset SERIAL1 already has this build (checksum ${fixture_sha:0:12} matches); skipping download and install." <<< "$output" \
	&& grep -q -- "-s SERIAL1 shell pm path io.github.nolesszz.meltdown" <<< "$log" \
	&& ! grep -q " install " <<< "$log" && ! grep -q "Checksum verified" <<< "$output" \
	&& [ ! -e "$tmp/meltdown-apk-cache" ] && grep -q "am start" <<< "$log"; then
	pass "same checksum on the headset: no download, no install, the suite runs"
else
	fail "same checksum on the headset: no download, no install, the suite runs"
fi

# #1437: never skip on doubt. A different build, no package, a failing
# `pm path` or no sha256sum on the headset all install.
for case in "other:$other_sha:" "missing::" "pmfail:$fixture_sha:fail" "nosum:$fixture_sha:nosum"; do
	IFS=: read -r name sha pm <<< "$case"
	HEADSET_SHA="$sha" PM="$pm" run_headset "SERIAL1\tdevice\n" "$passing_log"
	if [ "$status" -eq 0 ] && [ "$(grep -c -- "-s SERIAL1 install -r " <<< "$log")" -eq 1 ] \
		&& grep -q "Checksum verified" <<< "$output" && ! grep -q "skipping download" <<< "$output"; then
		pass "headset build check '$name': installs"
	else
		fail "headset build check '$name': installs"
	fi
done

# #1437: -Force and MELTDOWN_FORCE_INSTALL=1 install over the same build
# without asking the headset.
for how in switch env; do
	if [ "$how" = "switch" ]; then
		HEADSET_SHA="$fixture_sha" EXTRA_ARGS="-Force" run_headset "SERIAL1\tdevice\n" "$passing_log"
	else
		HEADSET_SHA="$fixture_sha" FORCE_ENV=1 run_headset "SERIAL1\tdevice\n" "$passing_log"
	fi
	if [ "$status" -eq 0 ] && [ "$(grep -c -- "install -r " <<< "$log")" -eq 1 ] \
		&& ! grep -q "pm path" <<< "$log" && grep -q "Installing whatever the headset holds" <<< "$output"; then
		pass "force by $how: installs the same build"
	else
		fail "force by $how: installs the same build"
	fi
done

# #1437: a rerun after a failed install takes the APK from the cache, and the
# cache keeps only the current build.
INSTALLS="full" run_headset "SERIAL1\tdevice\n" "$passing_log"
first_tmp="$tmp"
if [ "$status" -eq 1 ] && grep -q "INSTALL_FAILED_INSUFFICIENT_STORAGE" <<< "$output" \
	&& grep -qF "By hand: adb -s SERIAL1 install -r \"$first_tmp/meltdown-apk-cache/$fixture_sha/meltdown-quest-debug.apk\"" <<< "$output"; then
	pass "failed install: the manual command names the kept APK"
else
	fail "failed install: the manual command names the kept APK"
fi
mkdir -p "$first_tmp/meltdown-apk-cache/$other_sha"
CACHE_FROM="$first_tmp" run_headset "SERIAL1\tdevice\n" "$passing_log"
if [ "$status" -eq 0 ] && [ -f "$first_tmp/meltdown-apk-cache/$fixture_sha/meltdown-quest-debug.apk" ] \
	&& grep -qxF "Using the copy already downloaded (${fixture_sha:0:12})." <<< "$output" \
	&& ! grep -q "Checksum verified" <<< "$output" \
	&& [ "$(grep -c -- "install -r " <<< "$log")" -eq 1 ] \
	&& [ "$(ls "$tmp/meltdown-apk-cache")" = "$fixture_sha" ]; then
	pass "rerun after a failed install: cached APK used, older builds deleted"
else
	fail "rerun after a failed install: cached APK used, older builds deleted"
fi
