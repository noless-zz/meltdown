#!/usr/bin/env bash
# Checks .github/workflows/skin-packs.yml (#2759, SKN-5, DEV-10): it runs only
# when dispatched by hand, only on the owner's quest-pc runner and only from
# main, because the repository is public and the job runs on his machine.
# Usage: tools/test_skin_packs_workflow.sh [workflow file]
set -euo pipefail

file="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.github/workflows/skin-packs.yml}"
failures=0

check() {
	if grep -Eq "$2" "$file"; then
		echo "ok   $1"
	else
		echo "FAIL $1"
		failures=$((failures + 1))
	fi
}

refuse() {
	if grep -Eq "$2" "$file"; then
		echo "FAIL $1"
		failures=$((failures + 1))
	else
		echo "ok   $1"
	fi
}

check "dispatched by hand" '^  workflow_dispatch:'
refuse "no push, pull request or schedule trigger" '^  (push|pull_request|pull_request_target|schedule|workflow_run|issue_comment):'
check "runs on the quest-pc runner" 'runs-on: \[self-hosted, quest-pc\]'
check "only from main" "if: github.ref == 'refs/heads/main'"
check "checks out main" '^          ref: main$'
check "reads the repository only" '^  contents: read$'

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed"
	exit 1
fi
