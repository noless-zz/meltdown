#!/usr/bin/env bash
# Checks check_device_workflow.sh itself (#1517, #2754): it passes the workflow
# as it is, and fails by name when the schedule goes back to every night, a
# fixed wait in seconds comes back, a step waits for an unlock (#2858) or the limit of a job on the owner's PC no
# longer gives the nightly run its 300 minutes.
# Needs python3 with PyYAML and pwsh, as the check does.
# Usage: tools/test_check_device_workflow.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
workflow="$tools/../.github/workflows/device-acceptance.yml"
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

# Runs the check on the workflow after one sed edit; sets $status and $output.
check_with() {
	local edited="$work/edited$RANDOM$RANDOM.yml"
	sed -E "$1" "$workflow" > "$edited"
	status=0
	if cmp -s "$workflow" "$edited"; then
		output="the edit '$1' changed nothing: the workflow no longer has the line it looks for"
		status=99
		return
	fi
	output="$("$tools/check_device_workflow.sh" "$edited" 2>&1)" || status=$?
}

# $1: what the case is called, $2: the sed edit, $3: the words the failure must hold.
expect_fail() {
	check_with "$2"
	if [ "$status" -eq 1 ] && grep -q "FAIL .*$3" <<< "$output"; then
		pass "$1"
	else
		fail "$1"
	fi
}

status=0
output="$("$tools/check_device_workflow.sh" 2>&1)" || status=$?
if [ "$status" -eq 0 ] && grep -q "triggers, weekly schedule, runners, permissions and waits" <<< "$output"; then
	pass "the workflow as it is passes"
else
	fail "the workflow as it is passes"
fi

# The single-quoted text is sed and PowerShell, not bash.
# shellcheck disable=SC2016
expect_fail "the headset step passing -TimeoutSeconds again fails" \
	's/(device_acceptance\.ps1 -Suite \$env:SUITE)/\1 -TimeoutSeconds 900/' \
	"job headset passes -TimeoutSeconds"
# shellcheck disable=SC2016
expect_fail "the simulator step passing -TimeoutSeconds again fails" \
	's/(simulator_acceptance\.ps1 -Suite \$env:SUITE)/\1 -TimeoutSeconds $env:SUITE_TIMEOUT_SECONDS/' \
	"job simulator passes -TimeoutSeconds"
# shellcheck disable=SC2016
for value in 600 -1 '$env:UNLOCK_WAIT'; do
	expect_fail "the headset step waiting for an unlock ($value) fails" \
		's/(device_acceptance\.ps1 -Suite \$env:SUITE)/\1 -UnlockWaitSeconds '"$value"'/' \
		"job headset passes -UnlockWaitSeconds"
done
expect_fail "the schedule back to every night fails" \
	"s/cron: '23 1 \\* \\* 6'/cron: '23 1 * * *'/" \
	"the schedule must run once a week"
expect_fail "a second, nightly schedule beside the weekly one fails" \
	"s/^(    - cron: '23 1 \\* \\* 6')$/\\1\\n    - cron: '23 1 * * *'/" \
	"the schedule must run once a week"
expect_fail "a wait in seconds in the workflow's env fails" \
	's/^(  SUITE: .*)$/\1\n  SUITE_TIMEOUT_SECONDS: 900/' \
	"sets a wait in seconds in env"
expect_fail "a job limit without 300 minutes for the nightly run fails" \
	's/&& 300 \|\|/\&\& 30 ||/' \
	"must give the nightly run and .all. 300 minutes"
expect_fail "a job limit that forgets the scheduled run fails" \
	"s/github\.event_name == 'schedule' \|\| //" \
	"must give the nightly run and .all. 300 minutes"
expect_fail "the two jobs on the PC with different limits fail" \
	"0,/\(inputs\.suite == 'soak' && 60 \|\| 30\)/s//(inputs.suite == 'soak' \&\& 90 || 30)/" \
	"must share one timeout-minutes rule"

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All device workflow check tests passed"
