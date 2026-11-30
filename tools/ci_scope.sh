#!/usr/bin/env bash
# Says whether a CI run only carries devlog entries, so the workflow can skip
# the tests and builds for it (issue #1660). A devlog entry is status text:
# nothing in the game, the tools or the tests reads docs/devlog/.
#
# Usage:
#   tools/ci_scope.sh classify      file names on stdin, one per line
#   tools/ci_scope.sh pull_request  in a checkout of the pull request's merge commit
#   tools/ci_scope.sh push          in a checkout of main
# Prints "devlog_only=true" or "devlog_only=false". Anything it cannot work out
# is "false": a full run is the safe answer.
set -euo pipefail

classify() {
	local file seen=0
	while IFS= read -r file; do
		[ -z "$file" ] && continue
		seen=1
		case "$file" in
			docs/devlog/*) ;;
			*) echo "devlog_only=false"; return 0 ;;
		esac
	done
	# No changed file at all is not a devlog change: a re-run of a build whose
	# publish half failed must build again.
	if [ "$seen" -eq 1 ]; then
		echo "devlog_only=true"
	else
		echo "devlog_only=false"
	fi
}

mode="${1:-}"
case "$mode" in
	classify)
		classify
		;;
	pull_request)
		# The merge commit's first parent is main, so this is exactly what the
		# pull request would change. Needs a checkout two commits deep.
		if files="$(git diff --name-only HEAD^1 HEAD 2> /dev/null)"; then
			classify <<< "$files"
		else
			echo "devlog_only=false"
		fi
		;;
	push)
		# Against the published build, not the previous push: main keeps only
		# the newest waiting run, so a feature merge whose run was replaced by
		# a devlog push must still be built by that later run.
		tag="${RELEASE_TAG:-main-latest}"
		if git fetch --quiet --no-tags --depth=1 origin "refs/tags/${tag}:refs/tags/${tag}" 2> /dev/null \
			&& files="$(git diff --name-only "refs/tags/${tag}" HEAD 2> /dev/null)"; then
			classify <<< "$files"
		else
			echo "devlog_only=false"
		fi
		;;
	*)
		echo "usage: $0 classify|pull_request|push" >&2
		exit 2
		;;
esac
