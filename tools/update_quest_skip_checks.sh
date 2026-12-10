# shellcheck shell=bash
# Sourced by test_update_quest.sh, whose run_scenario, count_lines, pass and fail
# it uses, and whose $one, $two, $script, $release_commit, $tmp and $failures it
# shares (moved out of it, #2064, so each file stays under 300 lines): skipping
# a headset that already holds the build, --force and the APK cache, for the
# bash script and update_quest.ps1 alike (#1437).
# shellcheck disable=SC2154

# #1437: skip a headset that already holds the build; never skip on doubt.
fixture_sha="$(printf '%s\n' "Not a real APK: a fixture for tools/test_update_quest.sh." | sha256sum | cut -d' ' -f1)"
other_sha="1111111111111111111111111111111111111111111111111111111111111111"
for mode in sh ps; do
	if [ "$mode" = "ps" ]; then
		if ! command -v pwsh > /dev/null; then
			echo "FAIL pwsh is missing, so update_quest.ps1 was not checked" >&2
			failures=$((failures + 1))
			break
		fi
		ps_mode
		launch_arg="-Launch"
		force_arg="-Force"
		build_name="this build"
	else
		launch_arg="--launch"
		force_arg="--force"
		build_name="build ${release_commit:0:7}"
	fi

	HEADSET_SHA="$fixture_sha" run_scenario "$one" "$launch_arg"
	if [ "$status" -eq 0 ] && [ "$(count_lines "install")" -eq 0 ] \
		&& grep -qxF "Headset QUEST3A already has $build_name (checksum ${fixture_sha:0:12} matches); skipping download and install." <<< "$output" \
		&& ! grep -q "Checksum verified" <<< "$output" \
		&& ! grep -q "/meltdown-quest-debug.apk$" <<< "$downloads" \
		&& [ "$(count_lines "shell monkey")" -eq 1 ]; then
		pass "$mode: same checksum skips download and install, --launch still starts it"
	else
		fail "$mode: same checksum skips download and install, --launch still starts it (status $status)"
	fi

	for case in "other:$other_sha:" "missing::" "pmfail:$fixture_sha:fail" "nosum:$fixture_sha:nosum"; do
		IFS=: read -r name sha pm <<< "$case"
		HEADSET_SHA="$sha" PM="$pm" run_scenario "$one" "$launch_arg"
		if [ "$status" -eq 0 ] && [ "$(count_lines " install -r ")" -eq 1 ] \
			&& grep -q "Checksum verified" <<< "$output" && ! grep -q "skipping download" <<< "$output"; then
			pass "$mode: headset build check '$name' installs"
		else
			fail "$mode: headset build check '$name' installs (status $status)"
		fi
	done

	HEADSET_SHA="$fixture_sha" run_scenario "$one" "$launch_arg" "$force_arg"
	if [ "$status" -eq 0 ] && [ "$(count_lines " install -r ")" -eq 1 ] && [ "$(count_lines "pm path")" -eq 0 ]; then
		pass "$mode: $force_arg installs the same build"
	else
		fail "$mode: $force_arg installs the same build (status $status)"
	fi
	HEADSET_SHA="$fixture_sha" FORCE_ENV=1 run_scenario "$one" "$launch_arg"
	if [ "$status" -eq 0 ] && [ "$(count_lines " install -r ")" -eq 1 ] && [ "$(count_lines "pm path")" -eq 0 ]; then
		pass "$mode: MELTDOWN_FORCE_INSTALL=1 installs the same build"
	else
		fail "$mode: MELTDOWN_FORCE_INSTALL=1 installs the same build (status $status)"
	fi

	# Per headset: the current one is skipped, the other installed, one download.
	HEADSET_SHA="QUEST3A=$fixture_sha 192.168.1.20:5555=$other_sha" run_scenario "$two" "$launch_arg"
	if [ "$status" -eq 0 ] \
		&& [ "$(count_lines "^-s QUEST3A install")" -eq 0 ] \
		&& [ "$(count_lines "^-s 192.168.1.20:5555 install -r ")" -eq 1 ] \
		&& [ "$(grep -c "Checksum verified" <<< "$output")" -eq 1 ] \
		&& [ "$(count_lines "shell monkey")" -eq 2 ]; then
		pass "$mode: two headsets, one current: only the other installs, one download"
	else
		fail "$mode: two headsets, one current: only the other installs, one download (status $status)"
	fi

	# Both need it: still one download.
	run_scenario "$two" "$launch_arg"
	if [ "$status" -eq 0 ] && [ "$(count_lines " install -r ")" -eq 2 ] \
		&& [ "$(grep -c "Checksum verified" <<< "$output")" -eq 1 ]; then
		pass "$mode: two headsets that both need it: one download"
	else
		fail "$mode: two headsets that both need it: one download (status $status)"
	fi

	# A rerun after a failed install takes the cached APK; older builds go.
	BLANK=always run_scenario "$one" "$launch_arg"
	first_tmp="$tmp"
	mkdir -p "$first_tmp/meltdown-apk-cache/$other_sha"
	CACHE_FROM="$first_tmp" run_scenario "$one" "$launch_arg"
	if [ "$status" -eq 0 ] && [ "$(count_lines " install -r ")" -eq 1 ] \
		&& grep -qxF "Using the copy already downloaded (${fixture_sha:0:12})." <<< "$output" \
		&& ! grep -q "Checksum verified" <<< "$output" \
		&& ! grep -q "/meltdown-quest-debug.apk$" <<< "$downloads" \
		&& [ "$(ls "$tmp/meltdown-apk-cache")" = "$fixture_sha" ]; then
		pass "$mode: rerun after a failed install uses the cached APK, older builds deleted"
	else
		fail "$mode: rerun after a failed install uses the cached APK, older builds deleted (status $status)"
	fi

	# The download is still checked against the release's checksum.
	BAD_CHECKSUM=1 run_scenario "$one" "$launch_arg"
	if [ "$status" -ne 0 ] && [ "$(count_lines "install")" -eq 0 ] && grep -q "Checksum mismatch" <<< "$output"; then
		pass "$mode: checksum mismatch installs nothing"
	else
		fail "$mode: checksum mismatch installs nothing (status $status)"
	fi
done
