#!/usr/bin/env bash
# Checks tools/pr_release_pictures.sh and its two CI jobs (issue #2793): one
# changed and five equal pictures give a comment with one pair and five names, a
# second push edits that comment, a missing main picture is said; files with a
# wrong name, type or size are not published; cleaning removes only pictures of
# pull requests closed over 30 days ago; the drawing job only reads and the
# publishing job checks out main. gh is a stand-in.
# Usage: tools/test_pr_release_pictures.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/pr_release_pictures.sh"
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
lacks() { if grep -qF -- "$2" <<< "$1"; then echo no; else echo yes; fi; }
fails() { if "$@" > "$work/out.txt" 2>&1; then echo no; else echo yes; fi; }
count() { find "$1" -mindepth 1 -name "$2" | wc -l | tr -d ' '; }
names() { find "$1" -mindepth 1 -printf '%f\n' | LC_ALL=C sort | paste -sd ' ' -; }

# picture <file> <shade>: a small RGB PNG of one shade.
picture() {
	python3 - "$1" "$2" <<'PYTHON'
import struct, sys, zlib

shade = int(sys.argv[2])
raw = b"".join(b"\x00" + bytes([shade, 255 - shade, 80]) * 16 for _ in range(12))
def chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
with open(sys.argv[1], "wb") as out:
    out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 16, 12, 8, 2, 0, 0, 0))
              + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
PYTHON
}

# Which changes draw pictures.
look() { printf '%s\n' "$@" | "$script" touches-look; }
check "a view script changes the look" "$(same "$(look game/view/wall.gd)" look=true)"
check "an acceptance step changes the look" "$(same "$(look docs/x.md game/acceptance/suites/m6.json)" look=true)"
check "a unit test does not" "$(same "$(look game/tests/test_wall.gd)" look=false)"
check "a devlog entry does not" "$(same "$(look docs/devlog/2026-12-21-1709-builder-issue-1.md)" look=false)"
check "a tool that draws them does" "$(same "$(look tools/draw_release_pictures.sh)" look=true)"

places=(base_from_seat cockpit full_tavern g2_room_wall shaft_panel test_tunnel_wall)
first=1111111aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
second=2222222bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb

# accept: only plain PNG files named after a place and this commit, not too big.
given="$work/given"
mkdir "$given"
for place in "${places[@]}"; do picture "$given/$place-1111111.png" 10; done
picture "$given/cockpit-3333333.png" 10
picture "$given/../outside.png" 10
picture "$given/notes-1111111.png" 10
echo "<script>" > "$given/shaft_panel-1111111.png"
head -c 3000 /dev/zero >> "$given/g2_room_wall-1111111.png"
ln -s "$work/outside.png" "$given/full_tavern-1111111.png.png"
mkdir "$given/test_tunnel_wall-1111111.png.d"
PR_PICTURES_MAX_BYTES=2000 "$script" accept "$given" "$work/accepted" "$first" > "$work/accept.txt" 2>&1
accepted="$(names "$work/accepted")"
check "four good pictures are accepted" "$(same "$accepted" "base_from_seat-1111111.png cockpit-1111111.png full_tavern-1111111.png test_tunnel_wall-1111111.png")"
log="$(cat "$work/accept.txt")"
check "another commit's picture is refused" "$(has "$log" "refused cockpit-3333333.png: not a place's name with 1111111")"
check "a name that is no place is refused" "$(has "$log" "refused notes-1111111.png")"
check "a file that is no PNG is refused" "$(has "$log" "refused shaft_panel-1111111.png: not a PNG")"
check "a file over the size limit is refused" "$(has "$log" "refused g2_room_wall-1111111.png: 3")"
check "a link is refused" "$(has "$log" "refused full_tavern-1111111.png.png: not a plain file")"
check "a folder is refused" "$(has "$log" "refused test_tunnel_wall-1111111.png.d: not a plain file")"
mkdir "$work/empty"
check "nothing to accept fails" "$(fails "$script" accept "$work/empty" "$work/none" "$first")"
check "a short commit is refused" "$(fails "$script" accept "$given" "$work/none" 1111111)"

# gh as files: a folder per release, one file per comment, closed_at per pull request.
mkdir -p "$work/bin" "$work/releases/main-latest" "$work/comments" "$work/pulls"
cat > "$work/bin/gh" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
marker='<!-- meltdown-pr-pictures -->'
if [ "$1" = api ]; then
	if [ "$2" = -X ]; then
		file="${6#body=@}"
		case "$3" in
			POST) id=$(( $(find "$COMMENTS" -type f | wc -l) + 1 )); cp "$file" "$COMMENTS/$id" ;;
			PATCH) cp "$file" "$COMMENTS/${4##*/}" ;;
		esac
		echo '{}'
		exit 0
	fi
	case "$2" in
		*/comments\?*page=1)
			for comment in "$COMMENTS"/*; do
				[ -f "$comment" ] || continue
				if [ "$(head -n 1 "$comment")" = "$marker" ]; then found=true; else found=false; fi
				printf '%s\t%s\n' "$(basename "$comment")" "$found"
			done
			;;
		*/comments\?*) ;;
		*/pulls/*) cat "$PULLS/${2##*/}" ;;
		*) exit 1 ;;
	esac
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
	upload) for file in "$@"; do [ "$file" = --clobber ] || cp "$file" "$RELEASES/$tag/"; done ;;
	delete-asset) rm "$RELEASES/$tag/$1" ;;
	download) cp "$RELEASES/$tag/$2" "$4/" ;;
	*) exit 1 ;;
esac
FAKE
chmod +x "$work/bin/gh"
export RELEASES="$work/releases" COMMENTS="$work/comments" PULLS="$work/pulls" GH_REPO=o/r PATH="$work/bin:$PATH"
latest="$work/releases/main-latest"
pr="$work/releases/pr-pictures"
touch "$latest/meltdown-quest-debug.apk"
for place in "${places[@]}"; do picture "$latest/$place-0abcdef.png" 10; done

# One changed and five equal pictures.
mkdir "$work/one"
for place in "${places[@]}"; do picture "$work/one/$place-1111111.png" 10; done
picture "$work/one/cockpit-1111111.png" 200
"$script" publish "$work/one" 42 "$first" > /dev/null
comment="$(cat "$work/comments/1")"
check "one comment is written" "$(same "$(count "$work/comments" '*')" 1)"
check "it shows one pair" "$(same "$(grep -c '^| !\[' <<< "$comment")" 1)"
check "the pair is the cockpit" "$(has "$comment" "**cockpit**: 192 of 192 pixels changed (main 0abcdef")"
check "main's picture is on the left" "$(has "$comment" "| ![cockpit on main](https://github.com/o/r/releases/download/pr-pictures/pr42-cockpit-main-0abcdef.png) | ![cockpit on 1111111](https://github.com/o/r/releases/download/pr-pictures/pr42-cockpit-1111111.png) |")"
check "it names the five that did not change" "$(has "$comment" "Did not change: test_tunnel_wall, g2_room_wall, base_from_seat, full_tavern, shaft_panel.")"
check "only the pair is uploaded" "$(same "$(names "$pr")" "pr42-cockpit-1111111.png pr42-cockpit-main-0abcdef.png")"
check "main-latest is untouched" "$(same "$(count "$latest" '*')" 7)"

# A second push edits the comment, drops the first push's pictures, and says
# which main picture is missing.
mkdir "$work/two"
for place in "${places[@]}"; do picture "$work/two/$place-2222222.png" 10; done
picture "$work/two/shaft_panel-2222222.png" 90
rm "$work/two/full_tavern-2222222.png"
rm "$latest/g2_room_wall-0abcdef.png"
echo "an unrelated remark" > "$work/comments/2"
"$script" publish "$work/two" 42 "$second" > /dev/null
comment="$(cat "$work/comments/1")"
check "the second push edits the same comment" "$(same "$(count "$work/comments" '*')" 2)"
check "the edited comment shows the new pair" "$(has "$comment" "pr42-shaft_panel-2222222.png")"
check "and no longer the old one" "$(lacks "$comment" "cockpit-1111111")"
check "a missing main picture is said" "$(has "$comment" "**g2_room_wall**: main-latest has no picture of this place to compare with.")"
check "and the new one is shown" "$(has "$comment" "![g2_room_wall on 2222222](https://github.com/o/r/releases/download/pr-pictures/pr42-g2_room_wall-2222222.png)")"
check "a picture not drawn is named" "$(has "$comment" "Not drawn or not accepted: full_tavern.")"
check "the first push's pictures are removed" "$(same "$(names "$pr")" "pr42-g2_room_wall-2222222.png pr42-shaft_panel-2222222.png pr42-shaft_panel-main-0abcdef.png")"
check "the release is made once" "$(same "$(grep -c '^create pr-pictures' "$RELEASES.log")" 1)"
check "an unrelated comment is left alone" "$(same "$(cat "$work/comments/2")" "an unrelated remark")"
check "a pull request number must be a number" "$(fails "$script" publish "$work/two" 4x2 "$second")"

# Cleaning: #10 closed 31 days ago, #11 closed 29 days ago, #42 open.
now=$(date -u -d 2026-12-21T12:00:00Z +%s)
echo 2026-11-20T11:00:00Z > "$work/pulls/10"
echo 2026-11-22T13:00:00Z > "$work/pulls/11"
: > "$work/pulls/42"
picture "$pr/pr10-cockpit-1010101.png" 1
picture "$pr/pr10-cockpit-main-0abcdef.png" 1
picture "$pr/pr11-cockpit-1111110.png" 1
picture "$pr/pr100-cockpit-1001001.png" 1
echo 2026-12-20T00:00:00Z > "$work/pulls/100"
touch "$pr/notes.txt"
"$script" clean "$now" > "$work/clean.txt"
left="$(names "$pr")"
check "pictures of a pull request closed 31 days ago are removed" "$(same "$(count "$pr" 'pr10-*')" 0)"
check "every other file stays" "$(same "$left" "notes.txt pr100-cockpit-1001001.png pr11-cockpit-1111110.png pr42-g2_room_wall-2222222.png pr42-shaft_panel-2222222.png pr42-shaft_panel-main-0abcdef.png")"
check "it says what it removed" "$(has "$(cat "$work/clean.txt")" "Removed pr10-cockpit-1010101.png: #10 closed 31 days ago")"
rm -r "$pr"
check "no release is nothing to clean" "$(same "$("$script" clean "$now")" "No pr-pictures release")"

# The two jobs in ci.yml.
python3 - "$here/../.github/workflows/ci.yml" > "$work/jobs.txt" 2>&1 <<'PYTHON' || true
import sys

import yaml

with open(sys.argv[1], encoding="utf-8") as handle:
    jobs = yaml.safe_load(handle)["jobs"]
draw = jobs.get("pr-pictures-draw") or {}
publish = jobs.get("pr-pictures-publish") or {}
print("draw permissions:", draw.get("permissions"))
print("draw needs:", draw.get("needs"))
print("draw skips forks:", "head.repo.full_name == github.repository" in str(draw.get("if")))
print("draw skips batches:", "!startsWith(github.head_ref, 'batch-')" in str(draw.get("if")))
print("draw keeps no token:", all(step.get("with", {}).get("persist-credentials") is False
      for step in draw.get("steps", []) if str(step.get("uses", "")).startswith("actions/checkout")))
checkouts = [step for step in publish.get("steps", []) if str(step.get("uses", "")).startswith("actions/checkout")]
print("publish checkouts:", [step.get("with", {}).get("ref") for step in checkouts])
print("publish needs:", publish.get("needs"))
print("both may fail:", draw.get("continue-on-error") is True and publish.get("continue-on-error") is True)
PYTHON
jobs="$(cat "$work/jobs.txt")"
check "the drawing job may only read" "$(has "$jobs" "draw permissions: {'contents': 'read'}")"
check "the drawing job skips forks" "$(has "$jobs" "draw skips forks: True")"
check "the drawing job skips batch tests" "$(has "$jobs" "draw skips batches: True")"
check "the drawing job keeps no token in its checkout" "$(has "$jobs" "draw keeps no token: True")"
check "the publishing job checks out main only" "$(has "$jobs" "publish checkouts: ['main']")"
check "the publishing job waits for the drawing" "$(has "$jobs" "publish needs: pr-pictures-draw")"
check "neither turns a pull request red" "$(has "$jobs" "both may fail: True")"

if [ "$failures" -gt 0 ]; then
	echo "$failures checks failed" >&2
	exit 1
fi
echo "All pull request picture checks passed."
