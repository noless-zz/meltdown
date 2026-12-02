#!/usr/bin/env bash
# Checks tools/check_large_files.sh (#1621) on scratch repositories: a plain
# file over 1 MB fails and is named, the same file as a Git LFS pointer passes,
# a file at the limit passes, and this repository's own commit passes. The
# pointer is written by hand, so the test needs git but not git-lfs.
# Usage: tools/test_check_large_files.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/tools/check_large_files.sh"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
failures=0

fail() {
	echo "FAIL $1" >&2
	failures=$((failures + 1))
}

# new_repo <dir>: an empty repository that commits without any user config.
new_repo() {
	git init -q "$1"
	git -C "$1" config user.name test
	git -C "$1" config user.email test@example.invalid
	git -C "$1" config commit.gpgsign false
}

commit_all() {
	git -C "$1" add -A
	git -C "$1" commit -q -m "$2"
}

# A plain file over 1 MB fails, and the message names it, spaces and all.
plain="$scratch/plain"
new_repo "$plain"
mkdir -p "$plain/game/data/audio"
head -c 1100000 /dev/zero > "$plain/game/data/audio/long music.wav"
echo small > "$plain/readme.txt"
commit_all "$plain" "large plain file"
if out="$(CHECK_REPO="$plain" "$script" 2>&1)"; then
	fail "a plain 1.1 MB file passed: $out"
elif ! grep -q 'game/data/audio/long music.wav (1100000 bytes)' <<< "$out"; then
	fail "the failure did not name the file: $out"
elif grep -q 'readme.txt' <<< "$out"; then
	fail "a small file was named: $out"
fi

# The same file stored as an LFS pointer passes.
oid="$(sha256sum "$plain/game/data/audio/long music.wav" | cut -d ' ' -f 1)"
printf 'version https://git-lfs.github.com/spec/v1\noid sha256:%s\nsize 1100000\n' "$oid" \
	> "$plain/game/data/audio/long music.wav"
printf '*.wav filter=lfs diff=lfs merge=lfs -text\n' > "$plain/.gitattributes"
commit_all "$plain" "as an LFS pointer"
if ! out="$(CHECK_REPO="$plain" "$script" 2>&1)"; then
	fail "an LFS pointer failed: $out"
fi

# An older commit can be named: the plain file is still there.
if CHECK_REPO="$plain" "$script" HEAD~1 > /dev/null 2>&1; then
	fail "naming the earlier commit did not check that commit"
fi

# Exactly 1 MiB is not over the limit.
edge="$scratch/edge"
new_repo "$edge"
head -c 1048576 /dev/zero > "$edge/exact.png"
commit_all "$edge" "exactly at the limit"
if ! out="$(CHECK_REPO="$edge" "$script" 2>&1)"; then
	fail "a file of exactly 1048576 bytes failed: $out"
fi

# This repository's commit passes (on a pull request, its merge with main).
if ! out="$("$script" 2>&1)"; then
	fail "this repository has a large plain file: $out"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "check_large_files.sh: all checks passed"
