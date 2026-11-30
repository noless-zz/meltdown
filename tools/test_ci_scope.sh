#!/usr/bin/env bash
# Checks tools/ci_scope.sh: only a change wholly under docs/devlog/ may skip the
# tests and builds, and every doubtful case gets a full run (issue #1660).
# Usage: tools/test_ci_scope.sh
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ci_scope.sh"
failures=0

expect() {
	local name="$1" want="$2" got="$3"
	if [ "$got" = "devlog_only=$want" ]; then
		echo "ok   $name"
	else
		echo "FAIL $name: expected devlog_only=$want, got '$got'" >&2
		failures=$((failures + 1))
	fi
}

expect "one devlog entry" true "$(printf 'docs/devlog/2026-11-30-1145-reviewer.md\n' | "$script" classify)"
expect "two devlog entries" true "$(printf 'docs/devlog/a.md\ndocs/devlog/b.md\n' | "$script" classify)"
expect "devlog and code" false "$(printf 'docs/devlog/a.md\ngame/core/ship.gd\n' | "$script" classify)"
expect "another docs folder" false "$(printf 'docs/decisions/0015.md\n' | "$script" classify)"
expect "a name that only starts alike" false "$(printf 'docs/devlog-old/a.md\n' | "$script" classify)"
expect "a workflow" false "$(printf '.github/workflows/ci.yml\n' | "$script" classify)"
expect "no file" false "$(printf '' | "$script" classify)"

# The git modes, in a scratch repository.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
git_q() { git -C "$work/repo" -c user.name=t -c user.email=t@example.com "$@" > /dev/null 2>&1; }
mkdir -p "$work/origin" "$work/repo"
git -C "$work/origin" init --quiet --bare
git -C "$work/repo" init --quiet -b main
git_q remote add origin "$work/origin"
mkdir -p "$work/repo/docs/devlog" "$work/repo/game"
echo one > "$work/repo/game/a.gd"
git_q add -A
git_q commit -m base
git_q tag main-latest
git_q push origin main main-latest
git_q tag -d main-latest

echo entry > "$work/repo/docs/devlog/x.md"
git_q add -A
git_q commit -m devlog
expect "push: only a devlog entry since the build" true "$(cd "$work/repo" && "$script" push)"

echo two > "$work/repo/game/a.gd"
git_q add -A
git_q commit -m feature
echo entry2 > "$work/repo/docs/devlog/y.md"
git_q add -A
git_q commit -m devlog2
expect "push: a feature waits under a devlog entry" false "$(cd "$work/repo" && "$script" push)"
expect "push: no such tag" false "$(cd "$work/repo" && RELEASE_TAG=no-such-tag "$script" push)"

git_q checkout -b side HEAD~1
echo entry3 > "$work/repo/docs/devlog/z.md"
git_q add -A
git_q commit -m devlog3
git_q checkout main
git_q merge --no-ff side -m merge
expect "pull request: merge of a devlog entry" true "$(cd "$work/repo" && "$script" pull_request)"

git_q checkout -b side2 HEAD~1
echo three > "$work/repo/game/b.gd"
git_q add -A
git_q commit -m code
git_q checkout main
git_q merge --no-ff side2 -m merge2
expect "pull request: merge of code" false "$(cd "$work/repo" && "$script" pull_request)"

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All ci_scope checks passed."
