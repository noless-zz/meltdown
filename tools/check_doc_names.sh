#!/usr/bin/env bash
# The NAM-3 word check over Markdown files (#2240). The unit tests run the same
# check over the game's JSON data (`game/tests/name_check.gd`), but nothing
# checked the docs, and a design document such as docs/look-feel-benchmark.md
# is where a name from the original games could slip in. The banned words are
# read from name_check.gd, so the two checks never drift apart.
#
# A word is split as name_check.gd splits it: at anything that is not a
# letter, and where a lower-case letter meets a capital, so "guide_lights" and
# "PhoenixCannon" match but "Guided" does not.
#
# Usage: tools/check_doc_names.sh <file>...
# Prints "<file>:<line>: <word>" for each banned word and exits 1 if any.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
list="$root/game/tests/name_check.gd"

if [ "$#" -eq 0 ]; then
	echo "usage: tools/check_doc_names.sh <file>..." >&2
	exit 2
fi

python3 -I - "$list" "$@" <<'PY'
import re
import sys

source = open(sys.argv[1], encoding="utf-8").read()
match = re.search(r"const BANNED: Array\[String\] = \[(.*?)\]", source)
if match is None:
    print("no BANNED list in " + sys.argv[1], file=sys.stderr)
    sys.exit(2)
banned = set(re.findall(r'"([^"]+)"', match.group(1)))
if not banned:
    print("the BANNED list is empty", file=sys.stderr)
    sys.exit(2)


def words_in(text):
    found = []
    word = ""
    previous_lower = False
    for character in text:
        is_letter = character.lower() != character.upper()
        is_upper = is_letter and character == character.upper()
        if not is_letter or (is_upper and previous_lower):
            if word:
                found.append(word)
            word = ""
        if is_letter:
            word += character.lower()
        previous_lower = is_letter and not is_upper
    if word:
        found.append(word)
    return found


problems = 0
for path in sys.argv[2:]:
    with open(path, encoding="utf-8") as handle:
        for number, line in enumerate(handle, 1):
            for word in words_in(line):
                if word in banned:
                    print("%s:%d: %s" % (path, number, word))
                    problems += 1
sys.exit(1 if problems else 0)
PY
