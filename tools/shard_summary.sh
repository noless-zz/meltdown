#!/usr/bin/env bash
# Joins the results of the parallel unit-test shards into one job summary
# (issue #1636): the test count of all shards together, each shard's time and
# the ten slowest test files across the suite.
# Each shard leaves <dir>/shard-<i>.txt holding the lines run_tests.gd printed:
# "<n> tests, <f> failed", "SLOW <ms> <file>" and "Total time <ms> ms".
# Exits 1 if a shard's file is missing or has no test count, so a shard that
# never ran cannot pass as an empty one.
# Usage: tools/shard_summary.sh <shard count> <dir>
set -euo pipefail

count="${1:?usage: shard_summary.sh <shard count> <dir>}"
dir="${2:?usage: shard_summary.sh <shard count> <dir>}"
slowest=10

tests=0
failed=0
missing=()
rows=""
for i in $(seq 1 "$count"); do
	file="$dir/shard-$i.txt"
	line="$(grep -E '^[0-9]+ tests, [0-9]+ failed$' "$file" 2> /dev/null | tail -n 1 || true)"
	if [ -z "$line" ]; then
		missing+=("$i")
		continue
	fi
	shard_tests="${line%% tests,*}"
	shard_failed="${line#*, }"
	shard_failed="${shard_failed%% failed}"
	ms="$(sed -n 's/^Total time \([0-9]*\) ms$/\1/p' "$file" | tail -n 1)"
	tests=$((tests + shard_tests))
	failed=$((failed + shard_failed))
	rows+="| $i/$count | $shard_tests | $shard_failed | $(( ${ms:-0} / 1000 )) s |"$'\n'
done

echo "### Unit tests (headless)"
echo
echo "$tests tests, $failed failed, in $count shards."
echo
echo "| Shard | Tests | Failed | Time |"
echo "| --- | --- | --- | --- |"
printf '%s' "$rows"
echo
echo "Ten slowest test files:"
echo
echo "| File | Time |"
echo "| --- | --- |"
cat "$dir"/shard-*.txt 2> /dev/null | grep -E '^SLOW [0-9]+ ' | sort -k2,2nr -k3,3 | head -n "$slowest" |
	while read -r _ ms file; do
		printf '| %s | %d.%d s |\n' "$file" $((ms / 1000)) $((ms % 1000 / 100))
	done

if [ "${#missing[@]}" -gt 0 ]; then
	echo
	echo "No result from shard(s): ${missing[*]}"
	exit 1
fi
