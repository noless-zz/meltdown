#!/usr/bin/env bash
# Checks tools/check_doc_names.sh (#2240) on scratch files: a banned word fails
# and is named with its line, also inside snake_case and CamelCase names, while
# a longer word that starts with one ("Guided") passes. Then runs it over
# docs/skins.md (#2875) and docs/look-feel-benchmark.md, and checks the
# benchmark's shape: all eight qualities, each with a target, requirement IDs
# or "needs a requirements change", a gap line and a Quest 3 line, and at most
# eight first slices.
# Usage: tools/test_check_doc_names.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/tools/check_doc_names.sh"
doc="$root/docs/look-feel-benchmark.md"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
failures=0

fail() {
	echo "FAIL $1" >&2
	failures=$((failures + 1))
}

# expect_found <text> <word>: the check fails on <text> and names <word>.
expect_found() {
	printf 'first line\n%s\n' "$1" >"$scratch/doc.md"
	local out
	if out="$("$script" "$scratch/doc.md")"; then
		fail "passed although \"$1\" has \"$2\""
	elif [ "$out" != "$scratch/doc.md:2: $2" ]; then
		fail "for \"$1\" printed \"$out\""
	fi
}

expect_clean() {
	printf '%s\n' "$1" >"$scratch/doc.md"
	if ! "$script" "$scratch/doc.md" >/dev/null; then
		fail "failed on \"$1\""
	fi
}

expect_found "A DESCENT into the mine" "descent"
expect_found "see guide_lights.gd" "guide"
expect_found "the PhoenixCannon fires" "phoenix"
expect_clean "Preset 2 is Guided; the pilot descends."
expect_clean "Meltdown has no banned word here."

if "$script" >/dev/null 2>&1; then
	fail "passed with no file given"
fi

for checked in docs/look-feel-benchmark.md docs/skins.md; do
	if ! "$script" "$root/$checked"; then
		fail "$checked has a banned word"
	fi
done

# The shape of the benchmark (#2240, acceptance criterion 3).
for quality in 1 2 3 4 5 6 7 8; do
	section="$(awk -v head="### Q$quality " '
		index($0, head) == 1 { on = 1; next }
		/^##/ { on = 0 }
		on { print }
	' "$doc")"
	if [ -z "$section" ]; then
		fail "no section ### Q$quality"
		continue
	fi
	for label in Target Requirements Today Gap "Quest 3"; do
		if ! grep -q -- "^- \*\*$label\.\*\*" <<<"$section"; then
			fail "Q$quality has no **$label.** line"
		fi
	done
	requirements="$(awk '
		/^- \*\*Requirements\.\*\*/ { on = 1 }
		on && /^- \*\*/ && !/^- \*\*Requirements\.\*\*/ { on = 0 }
		on { print }
	' <<<"$section")"
	if ! grep -Eq '[A-Z]{2,4}-[0-9]+|needs a requirements change' <<<"$requirements"; then
		fail "Q$quality names no requirement ID"
	fi
done

slices="$(awk '
	/^## Suggested first slices/ { on = 1; next }
	/^## / { on = 0 }
	on && /^[0-9]+\. / { count++ }
	END { print count + 0 }
' "$doc")"
if [ "$slices" -lt 1 ] || [ "$slices" -gt 8 ]; then
	fail "$slices first slices, want 1 to 8"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures failure(s)" >&2
	exit 1
fi
echo "check_doc_names: all passed"
