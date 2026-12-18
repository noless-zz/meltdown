#!/usr/bin/env bash
# Runs tools/pull_remarks_checks.sh (#2549): tools/pull_remarks.ps1 against a
# stub adb and a fixture headset folder, so no headset or Windows is needed.
# CI runs every tools/test_*.sh by name; the checks themselves live in the
# sourced file, as the device acceptance checks do. Needs pwsh, which GitHub's
# Ubuntu runners have.
# Usage: tools/test_pull_remarks.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixtures="$tools/fixtures/pull_remarks"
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

# shellcheck source=tools/pull_remarks_checks.sh
source "$tools/pull_remarks_checks.sh"

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All pull_remarks checks passed"
