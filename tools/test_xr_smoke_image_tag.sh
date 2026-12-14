#!/usr/bin/env bash
# Checks tools/xr_smoke_image_tag.sh (issue #2431): a 16-digit tag and a lower-case
# image name that uses it, the same for the same recipe and different when the
# Dockerfile or the Godot version changes. Then checks that ci.yml runs the XR smoke
# test inside that image, keyed in the cache on the tag, and installs no packages
# in the job itself.
# Usage: tools/test_xr_smoke_image_tag.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/tools/xr_smoke_image_tag.sh"
workflow="$root/.github/workflows/ci.yml"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
failures=0

fail() {
	echo "FAIL $1" >&2
	failures=$((failures + 1))
}

printf 'FROM ubuntu:26.04\n' >"$scratch/Dockerfile"
first="$("$script" Some-Owner/meltdown 4.7.2-stable "$scratch/Dockerfile")"
pattern=$'^tag=([0-9a-f]{16})\nimage=meltdown-xr-smoke-some-owner:([0-9a-f]{16})$'
if ! [[ "$first" =~ $pattern ]] \
	|| [ "${BASH_REMATCH[1]}" != "${BASH_REMATCH[2]}" ]; then
	fail "unexpected name: $first"
fi

again="$("$script" Some-Owner/meltdown 4.7.2-stable "$scratch/Dockerfile")"
[ "$again" = "$first" ] || fail "same recipe gave $again after $first"

other_godot="$("$script" Some-Owner/meltdown 4.8-stable "$scratch/Dockerfile")"
[ "$other_godot" != "$first" ] || fail "a new Godot version kept the name $first"

printf 'RUN true\n' >>"$scratch/Dockerfile"
other_file="$("$script" Some-Owner/meltdown 4.7.2-stable "$scratch/Dockerfile")"
[ "$other_file" != "$first" ] || fail "a changed Dockerfile kept the name $first"

if "$script" Some-Owner/meltdown 2>/dev/null; then
	fail "ran without a Godot version"
fi
if "$script" Some-Owner/meltdown 4.7.2-stable "$scratch/missing" 2>/dev/null; then
	fail "ran without a Dockerfile"
fi

# The real recipe gives a name too.
"$script" noless-zz/meltdown 4.7.2-stable >/dev/null || fail "the repository's Dockerfile gave no name"

# The job itself: the image keyed on the tag, run in it, no package install of its own.
job="$(awk '/^  xr-smoke:/{on=1; print; next} on && /^  [a-z][a-z-]*:$/{exit} on' "$workflow")"
# shellcheck disable=SC2016 # the workflow's own expressions, matched as written
grep -qF 'key: xr-smoke-image-${{ steps.image.outputs.tag }}' <<<"$job" || fail "the cached image is not keyed on the tag"
# shellcheck disable=SC2016
grep -qF 'docker run --rm -v "$GITHUB_WORKSPACE:/work" -w /work "$IMAGE"' <<<"$job" || fail "xr-smoke does not run in the image"
if grep -q 'apt-get' <<<"$job"; then
	fail "xr-smoke still installs packages itself"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "xr_smoke_image_tag.sh: all checks passed"
