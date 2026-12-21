#!/usr/bin/env bash
# Checks tools/compare_pictures.py (issue #2793): the same pixels saved with
# other filters are the same picture, a colour step or a few stray pixels do not
# count, a changed area or size does, and a file that is no PNG is refused.
# Usage: tools/test_compare_pictures.sh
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
# Prints the comparison's exit code and its line.
compare() { python3 "$here/compare_pictures.py" "$1" "$2" 2>&1 && echo "exit 0" || echo "exit $?"; }
has() { if grep -qF -- "$2" <<< "$1"; then echo yes; else echo no; fi; }

# picture <file> <width> <height> <filter 0-4> [<x0> <y0> <x1> <y1> <shift>]:
# a gradient, with an optional box whose channels are moved by <shift>.
picture() {
	python3 - "$@" <<'PYTHON'
import struct, sys, zlib

path, width, height, kind = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
box = [int(value) for value in sys.argv[5:10]] if len(sys.argv) > 5 else None
rows = []
for y in range(height):
    row = bytearray()
    for x in range(width):
        pixel = [(x * 5) % 256, (y * 3) % 256, (x + y) % 256]
        # A shift of up to 8 is a colour step and stops at white; a larger one wraps,
        # as a different colour would.
        if box and box[0] <= x < box[2] and box[1] <= y < box[3]:
            pixel = [(value + box[4]) % 256 if box[4] > 8 else min(255, value + box[4]) for value in pixel]
        row += bytes(pixel)
    rows.append(row)
raw = bytearray()
previous = bytearray(width * 3)
for row in rows:
    raw.append(kind)
    for i, value in enumerate(row):
        left = row[i - 3] if i >= 3 else 0
        up = previous[i]
        corner = previous[i - 3] if i >= 3 else 0
        if kind == 0:
            guess = 0
        elif kind == 1:
            guess = left
        elif kind == 2:
            guess = up
        elif kind == 3:
            guess = (left + up) >> 1
        else:
            p = left + up - corner
            pa, pb, pc = abs(p - left), abs(p - up), abs(p - corner)
            guess = left if pa <= pb and pa <= pc else (up if pb <= pc else corner)
        raw.append((value - guess) & 255)
    previous = row

def chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

with open(path, "wb") as out:
    out.write(b"\x89PNG\r\n\x1a\n")
    out.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
    out.write(chunk(b"IDAT", zlib.compress(bytes(raw))))
    out.write(chunk(b"IEND", b""))
PYTHON
}

picture "$work/plain.png" 120 80 0
for kind in 1 2 3 4; do
	picture "$work/filter$kind.png" 120 80 "$kind"
	check "the same pixels with filter $kind are the same" "$(has "$(compare "$work/plain.png" "$work/filter$kind.png")" "same")"
done
check "a picture is the same as itself" "$(has "$(compare "$work/plain.png" "$work/plain.png")" "exit 0")"

picture "$work/step.png" 120 80 4 0 0 120 80 5
check "a colour step of 5 everywhere is the same" "$(has "$(compare "$work/plain.png" "$work/step.png")" "same")"

# 9 of 9,600 pixels is under the 0.1 % that may move.
picture "$work/specks.png" 120 80 4 10 10 13 13 100
check "a few stray pixels are the same" "$(has "$(compare "$work/plain.png" "$work/specks.png")" "same")"

picture "$work/box.png" 120 80 4 20 20 60 50 100
out="$(compare "$work/plain.png" "$work/box.png")"
check "a changed box differs" "$(has "$out" "exit 1")"
check "and says how many pixels changed" "$(has "$out" "differs: 1200 of 9600 pixels changed")"

picture "$work/wide.png" 121 80 0
check "another size differs" "$(has "$(compare "$work/plain.png" "$work/wide.png")" "differs: the size or colour type changed (120x80 to 121x80)")"

echo "not a picture" > "$work/text.png"
out="$(compare "$work/plain.png" "$work/text.png")"
check "a file that is no PNG is refused" "$(has "$out" "exit 2")"
check "and named" "$(has "$out" "text.png is not a PNG")"
check "a missing file is refused" "$(has "$(compare "$work/plain.png" "$work/none.png")" "exit 2")"
head -c 60 "$work/plain.png" > "$work/cut.png"
check "a cut-off file is refused" "$(has "$(compare "$work/plain.png" "$work/cut.png")" "exit 2")"

if [ "$failures" -gt 0 ]; then
	echo "$failures checks failed" >&2
	exit 1
fi
echo "All picture comparison checks passed."
