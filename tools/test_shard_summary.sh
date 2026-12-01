#!/usr/bin/env bash
# Checks tools/shard_summary.sh (issue #1636): the test counts of the shards add
# up, the ten slowest files come out longest first across shards, and a shard
# with no result fails the summary.
# Usage: tools/test_shard_summary.sh
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/shard_summary.sh"
failures=0
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

check() {
	local name="$1" ok="$2"
	if [ "$ok" = yes ]; then
		echo "ok   $name"
	else
		echo "FAIL $name" >&2
		failures=$((failures + 1))
	fi
}

has() { if grep -qF -- "$2" <<< "$1"; then echo yes; else echo no; fi; }

mkdir -p "$work/two"
{
	echo "Shard 1/2: 3 files"
	echo "10 tests, 0 failed"
	for i in 1 2 3 4 5 6; do echo "SLOW $((i * 1000)) test_a$i.gd"; done
	echo "Total time 21000 ms"
} > "$work/two/shard-1.txt"
{
	echo "Shard 2/2: 3 files"
	echo "7 tests, 1 failed"
	for i in 1 2 3 4 5 6; do echo "SLOW $((i * 1000 + 500)) test_b$i.gd"; done
	echo "Total time 27000 ms"
} > "$work/two/shard-2.txt"

out="$("$script" 2 "$work/two")"
check "counts add up" "$(has "$out" "17 tests, 1 failed, in 2 shards.")"
check "shard rows" "$(has "$out" "| 2/2 | 7 | 1 | 27 s |")"
slow="$(grep -E '^\| test_' <<< "$out")"
check "ten slowest" "$([ "$(wc -l <<< "$slow")" -eq 10 ] && echo yes || echo no)"
check "longest first" "$([ "$(head -n 1 <<< "$slow")" = "| test_b6.gd | 6.5 s |" ] && echo yes || echo no)"
check "across shards" "$(has "$(tail -n 1 <<< "$slow")" "test_a2.gd")"

if "$script" 3 "$work/two" > "$work/out.txt"; then
	check "a missing shard fails" no
else
	check "a missing shard fails" "$(has "$(cat "$work/out.txt")" "No result from shard(s): 3")"
fi

mkdir -p "$work/empty"
echo "SLOW 5 test_x.gd" > "$work/empty/shard-1.txt"
if "$script" 1 "$work/empty" > /dev/null; then
	check "a shard with no test count fails" no
else
	check "a shard with no test count fails" yes
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All shard summary checks passed."
