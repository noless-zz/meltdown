#!/usr/bin/env bash
# Prints the XR smoke test's image name as a GitHub output line (issue #2431):
#   image=ghcr.io/<owner>/meltdown-xr-smoke:<tag>
# The tag is the first 16 hex digits of the SHA-256 of the Dockerfile and the Godot
# version, so the name changes exactly when the image's recipe does, and CI can tell
# from the registry whether a build is needed.
#
# Usage: tools/xr_smoke_image_tag.sh <owner/repo> <godot-version> [dockerfile]
set -euo pipefail

if [ "$#" -lt 2 ] || [ -z "$1" ] || [ -z "$2" ]; then
	echo "usage: $0 <owner/repo> <godot-version> [dockerfile]" >&2
	exit 2
fi

repository="$1"
godot_version="$2"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dockerfile="${3:-$root/tools/xr_smoke_image/Dockerfile}"

if [ ! -f "$dockerfile" ]; then
	echo "no Dockerfile at $dockerfile" >&2
	exit 1
fi

# Registry names must be lower case; GitHub owners may not be.
owner="$(printf '%s' "${repository%%/*}" | tr '[:upper:]' '[:lower:]')"
tag="$({ cat "$dockerfile"; printf 'GODOT_VERSION=%s\n' "$godot_version"; } | sha256sum | cut -c 1-16)"
echo "image=ghcr.io/${owner}/meltdown-xr-smoke:${tag}"
