#!/usr/bin/env bash
# Fails when a committed file over 1 MB is stored in plain git instead of Git
# LFS, naming each one (ARC-5, issue #1621). The owner's rule: files over 1 MB
# go through LFS. It reads the committed blobs, not the working tree, because
# a checkout that fetched LFS files holds their real contents there, while the
# commit holds only a pointer of about 130 bytes. So a blob over the limit is
# never a pointer, and its path is reported.
# Usage: tools/check_large_files.sh [commit, default HEAD]
# LARGE_FILE_LIMIT (bytes, default 1048576) exists only for the test script.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo="${CHECK_REPO:-$root}"
commit="${1:-HEAD}"
limit="${LARGE_FILE_LIMIT:-1048576}"

# `ls-tree -l` prints "<mode> <type> <object> <size>\t<path>"; -z keeps any
# path intact. Only blobs: submodules have no size.
large="$(git -C "$repo" ls-tree -r -l -z "$commit" \
	| awk -v RS='\0' -v limit="$limit" '
		{
			split($0, parts, "\t")
			split(parts[1], fields, " ")
			if (fields[2] == "blob" && fields[4] + 0 > limit) {
				printf "%s (%d bytes)\n", parts[2], fields[4]
			}
		}')"

if [ -n "$large" ]; then
	echo "These files are over $limit bytes and not in Git LFS (ARC-5, see docs/contributing.md):" >&2
	echo "$large" >&2
	echo "Track their type in .gitattributes with 'git lfs track', then 'git add --renormalize' them." >&2
	exit 1
fi
echo "No file over $limit bytes is stored outside Git LFS"
