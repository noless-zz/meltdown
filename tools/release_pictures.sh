#!/usr/bin/env bash
# The fixed set of simulator pictures kept with every build of main (issue
# #2590, DEV-6, DEV-8, GFX-1). Which pictures is data:
# game/acceptance/release_pictures.json names each one, the acceptance step
# that saves it and which of that step's pictures is kept.
#
# Usage:
#   tools/release_pictures.sh list
#       One line per picture: name, suite, step and file, separated by tabs.
#   tools/release_pictures.sh pick <results> <commit-sha> <out>
#       Copies each picture from <results>/<suite>/<step>_<shot>.png to
#       <out>/<name>-<short hash>.png. When one is missing or is not a PNG it
#       names every such picture, copies none and fails.
# MELTDOWN_PICTURES_LIST: another list, for tools/test_release_pictures.sh.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
list_file="${MELTDOWN_PICTURES_LIST:-$root/game/acceptance/release_pictures.json}"
# As long as the short hash the build shows (game/meta/build_info.gd).
hash_length=7

usage() {
	echo "Usage: $0 list | pick <results> <commit-sha> <out>" >&2
	exit 2
}

# python3, not jq: the image the pictures are drawn in has no jq.
list() {
	python3 - "$list_file" <<'PYTHON'
import json, re, sys

with open(sys.argv[1], encoding="utf-8") as source:
    pictures = json.load(source)["pictures"]
for field in ("name", "suite", "step", "shot"):
    for picture in pictures:
        if not re.fullmatch(r"[a-z0-9_]+", picture[field]):
            sys.exit("release_pictures: %r is not a plain %s" % (picture[field], field))
names = [picture["name"] for picture in pictures]
if not names or len(set(names)) != len(names):
    sys.exit("release_pictures: the list is empty or names a picture twice")
for picture in pictures:
    print(picture["name"], picture["suite"], picture["step"],
          "%s_%s.png" % (picture["step"], picture["shot"]), sep="\t")
PYTHON
}

# PNG files start with these eight bytes.
is_png() {
	[ "$(head -c 8 "$1" | od -An -tx1 | tr -d ' \n')" = 89504e470d0a1a0a ]
}

pick() {
	local results="$1" commit="$2" out="$3"
	if ! [[ "$commit" =~ ^[0-9a-f]{40}$ ]]; then
		echo "release_pictures: the commit must be 40 hexadecimal characters, got '$commit'" >&2
		exit 2
	fi
	local rows name suite step file bad=0
	rows="$(list)"
	while IFS=$'\t' read -r name suite step file; do
		if [ ! -f "$results/$suite/$file" ]; then
			echo "release_pictures: $name is missing: step $suite/$step saved no $file" >&2
			bad=$((bad + 1))
		elif ! is_png "$results/$suite/$file"; then
			echo "release_pictures: $name is not a PNG: $suite/$file" >&2
			bad=$((bad + 1))
		fi
	done <<< "$rows"
	if [ "$bad" -gt 0 ]; then
		echo "release_pictures: $bad of $(wc -l <<< "$rows") pictures cannot be kept, so none were copied" >&2
		exit 1
	fi
	mkdir -p "$out"
	while IFS=$'\t' read -r name suite step file; do
		cp "$results/$suite/$file" "$out/$name-${commit:0:$hash_length}.png"
		echo "$name-${commit:0:$hash_length}.png"
	done <<< "$rows"
}

case "${1:-}" in
	list)
		[ "$#" -eq 1 ] || usage
		list
		;;
	pick)
		[ "$#" -eq 4 ] || usage
		pick "$2" "$3" "$4"
		;;
	*) usage ;;
esac
