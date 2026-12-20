#!/usr/bin/env bash
# Checks tools/release_pictures.sh and tools/publish_release_pictures.sh (issue
# #2590): the right six files are picked and named by the build's hash, a
# missing or broken one fails by name, and publishing keeps every set on a
# dated release and only the newest on main-latest. gh is a stand-in.
# Usage: tools/test_release_pictures.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
failures=0
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

check() {
	if [ "$2" = yes ]; then
		echo "ok   $1"
	else
		echo "FAIL $1" >&2
		failures=$((failures + 1))
	fi
}
same() { if [ "$1" = "$2" ]; then echo yes; else echo no; fi; }
has() { if grep -qF -- "$2" <<< "$1"; then echo yes; else echo no; fi; }
fails() { if "$@" > "$work/out.txt" 2>&1; then echo no; else echo yes; fi; }

sha=0123456789abcdef0123456789abcdef01234567
png() { printf '\x89PNG\r\n\x1a\n%s' "$2" > "$1"; }

# A results folder as the steps leave it, with the pictures that are not kept.
results="$work/results"
mkdir -p "$results/m6"
kept=(wall_centres_headlight wall_centres_g2_headlight base_layout_seat cockpit_look_700 tavern_crowd_full shaft_choice_look_open)
for file in "${kept[@]}" wall_centres_edge_lights wall_centres_headlight_judged base_layout_doorway cockpit_look_1450 tavern_crowd_60; do
	png "$results/m6/$file.png" "$file"
done

"$here/release_pictures.sh" pick "$results" "$sha" "$work/one" > "$work/first.txt"
wanted="base_from_seat-0123456.png
cockpit-0123456.png
full_tavern-0123456.png
g2_room_wall-0123456.png
shaft_panel-0123456.png
test_tunnel_wall-0123456.png"
check "six files, named by the short hash" "$(same "$(cd "$work/one" && printf '%s\n' ./* | sed 's|^\./||' | LC_ALL=C sort)" "$wanted")"
check "the tunnel wall is the headlight picture" "$(same "$(tail -c 22 "$work/one/test_tunnel_wall-0123456.png")" wall_centres_headlight)"
check "the cockpit is the picture at tick 700" "$(same "$(tail -c 16 "$work/one/cockpit-0123456.png")" cockpit_look_700)"
check "the tavern is the fullest one" "$(same "$(tail -c 17 "$work/one/full_tavern-0123456.png")" tavern_crowd_full)"
"$here/release_pictures.sh" pick "$results" "$sha" "$work/two" > "$work/second.txt"
check "the same results give the same names" "$(same "$(cat "$work/first.txt")" "$(cat "$work/second.txt")")"

rm "$results/m6/tavern_crowd_full.png"
echo "not a picture" > "$results/m6/base_layout_seat.png"
check "a missing picture fails" "$(fails "$here/release_pictures.sh" pick "$results" "$sha" "$work/three")"
check "it is named with its step" "$(has "$(cat "$work/out.txt")" "full_tavern is missing: step m6/tavern_crowd saved no tavern_crowd_full.png")"
check "a file that is no PNG is named" "$(has "$(cat "$work/out.txt")" "base_from_seat is not a PNG")"
check "nothing is copied" "$([ ! -e "$work/three" ] && echo yes || echo no)"
check "a short commit is refused" "$(fails "$here/release_pictures.sh" pick "$results" 0123456 "$work/four")"

echo '{"pictures": [{"name": "a", "suite": "m6", "step": "../b", "shot": "c"}]}' > "$work/bad.json"
check "a list that leaves its folder is refused" "$(MELTDOWN_PICTURES_LIST="$work/bad.json" fails "$here/release_pictures.sh" list)"

# A game that has ended its step but hangs while quitting does not hold CI.
mkdir "$work/game"
printf '#!/bin/sh\necho "Meltdown: acceptance: exit 0"\nexec sleep 120\n' > "$work/game/xvfb-run"
chmod +x "$work/game/xvfb-run"
echo '{"pictures": [{"name": "a", "suite": "m6", "step": "b", "shot": "c"}]}' > "$work/single.json"
started="$SECONDS"
drawn="$(MELTDOWN_PICTURES_LIST="$work/single.json" PATH="$work/game:$PATH" "$here/draw_release_pictures.sh" "$work/drawn" 2>&1)"
check "a game that hangs while quitting is ended" "$(has "$drawn" "a: the game hung while quitting")"
check "long before its time limit" "$([ $((SECONDS - started)) -lt 60 ] && echo yes || echo no)"

# gh as files: one folder per release. It fails uploads to $GH_FAIL, and knows
# main's order from $GH_HISTORY, oldest commit first.
mkdir -p "$work/bin" "$work/releases/main-latest"
cat > "$work/bin/gh" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
if [ "$1" = api ]; then
	range="${2#repos/o/r/compare/}"
	base="$(grep -n "^${range%...*}" "$GH_HISTORY" | cut -d : -f 1)"
	head="$(grep -n "^${range#*...}" "$GH_HISTORY" | cut -d : -f 1)"
	if [ "$head" -gt "$base" ]; then echo ahead; else echo behind; fi
	exit 0
fi
action="$2" tag="$3"
shift 3
echo "$action $tag" >> "$RELEASES.log"
case "$action" in
	view)
		[ -d "$RELEASES/$tag" ] || exit 1
		ls "$RELEASES/$tag"
		;;
	create) mkdir "$RELEASES/$tag" ;;
	upload)
		[ "$tag" != "${GH_FAIL:-}" ] || exit 1
		for file in "$@"; do [ "$file" = --clobber ] || cp "$file" "$RELEASES/$tag/"; done
		;;
	delete-asset) rm "$RELEASES/$tag/$1" ;;
	*) exit 1 ;;
esac
FAKE
chmod +x "$work/bin/gh"
export RELEASES="$work/releases" GH_REPO=o/r GH_HISTORY="$work/history.txt" PATH="$work/bin:$PATH"
latest="$work/releases/main-latest"
touch "$latest/meltdown-quest-debug.apk" "$latest/cockpit-notes.png"
cp "$work/one"/*.png "$latest/"
mkdir "$work/new"
for file in "$work/one"/*.png; do cp "$file" "$work/new/$(basename "${file/0123456/fedcba9}")"; done
new_sha=fedcba9876543210fedcba9876543210fedcba98
printf '%s\n' "$sha" "$new_sha" > "$GH_HISTORY"

check "a dated release that cannot be written fails" "$(GH_FAIL=pictures-2026-12-18 fails "$here/publish_release_pictures.sh" "$work/new" "$new_sha" 2026-12-18)"
check "and main-latest keeps the older set" "$([ -f "$latest/cockpit-0123456.png" ] && [ ! -f "$latest/cockpit-fedcba9.png" ] && echo yes || echo no)"
"$here/publish_release_pictures.sh" "$work/new" "$new_sha" 2026-12-18 > /dev/null
count() { find "$1" -name "$2" | wc -l | tr -d ' '; }
check "the dated release has the set" "$(same "$(count "$work/releases/pictures-2026-12-18" '*-fedcba9.png')" 6)"
check "main-latest has the new set" "$(same "$(count "$latest" '*-fedcba9.png')" 6)"
check "main-latest drops the older set" "$(same "$(count "$latest" '*-0123456.png')" 0)"
check "other files on main-latest stay" "$([ -f "$latest/meltdown-quest-debug.apk" ] && [ -f "$latest/cockpit-notes.png" ] && echo yes || echo no)"
"$here/publish_release_pictures.sh" "$work/one" "$sha" 2026-12-18 > /dev/null
check "the day's release keeps both sets" "$(same "$(count "$work/releases/pictures-2026-12-18" '*.png')" 12)"
check "the day's release is made once" "$(same "$(grep -c '^create' "$RELEASES.log")" 1)"
check "an older build does not replace the newer set" "$(same "$(count "$latest" '*-fedcba9.png') $(count "$latest" '*-0123456.png')" "6 0")"
"$here/publish_release_pictures.sh" "$work/new" "$new_sha" 2026-12-18 > /dev/null
check "a re-run of the newest build keeps its set" "$(same "$(count "$latest" '*-fedcba9.png')" 6)"
: > "$GH_HISTORY"
check "an order GitHub cannot give fails" "$(fails "$here/publish_release_pictures.sh" "$work/one" "$sha" 2026-12-18)"
check "and main-latest keeps its set" "$(same "$(count "$latest" '*-fedcba9.png') $(count "$latest" '*-0123456.png')" "6 0")"
rm "$latest"/*-fedcba9.png
"$here/publish_release_pictures.sh" "$work/one" "$sha" 2026-12-18 > /dev/null
check "a release without a set gets one" "$(same "$(count "$latest" '*-0123456.png')" 6)"
mkdir "$work/none"
check "an empty folder fails" "$(fails "$here/publish_release_pictures.sh" "$work/none" "$sha" 2026-12-18)"

if [ "$failures" -gt 0 ]; then
	echo "$failures checks failed" >&2
	exit 1
fi
echo "All release picture checks passed."
