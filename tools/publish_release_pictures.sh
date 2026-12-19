#!/usr/bin/env bash
# Puts a build's fixed pictures (issue #2590) on the rolling main-latest
# release, and keeps every build's set on a dated pre-release.
#
# GitHub allows 1,000 files on one release. main publishes up to about 35
# builds a day, six pictures each, so keeping every set on main-latest would
# stop uploads within a week or two. Each set therefore also goes to the
# release `pictures-<date>` of its day, and main-latest keeps only the newest.
# A set is removed from main-latest only after its copy is on a dated release:
# every set comes through here, and the dated upload is first.
#
# An older build never replaces a newer one's set on main-latest, so a re-run of
# an old CI run only writes its dated release. The build is compared with the
# set that is there, not with the newest commit on main: that is often a devlog
# entry, which publishes no build and would leave main-latest with no new set.
# Two runs at once would race between the look and the upload; CI's concurrency
# group lets only one run on main go at a time.
#
# Usage: tools/publish_release_pictures.sh <pictures> <commit-sha> <YYYY-MM-DD>
# Needs gh, with GH_TOKEN and GH_REPO set. RELEASE_TAG: default main-latest.
set -euo pipefail

if [ "$#" -ne 3 ]; then
	echo "Usage: $0 <pictures> <commit-sha> <YYYY-MM-DD>" >&2
	exit 2
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pictures="$1"
commit="$2"
day="$3"
latest="${RELEASE_TAG:-main-latest}"
if ! [[ "$day" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
	echo "The day must be YYYY-MM-DD, got '$day'" >&2
	exit 2
fi

shopt -s nullglob
files=("$pictures"/*.png)
if [ "${#files[@]}" -eq 0 ]; then
	echo "No pictures in $pictures" >&2
	exit 1
fi

dated="pictures-$day"
if ! gh release view "$dated" > /dev/null 2>&1; then
	gh release create "$dated" --prerelease --target "$commit" --title "Pictures $day" \
		--notes "The same places drawn from every main build published on $day, named by the build's short hash, to compare the look from build to build. Not a build to install."
fi
gh release upload "$dated" "${files[@]}" --clobber

# Only names this set could have had are touched, so a build is never removed.
names="$("$root/tools/release_pictures.sh" list | cut -f 1 | paste -sd '|' -)"
on_latest="$(gh release view "$latest" --json assets --jq '.assets[].name')"
older=()
hashes=()
while IFS= read -r asset; do
	if [[ "$asset" =~ ^($names)-([0-9a-f]{7})\.png$ ]] && [ "${BASH_REMATCH[2]}" != "${commit:0:7}" ]; then
		older+=("$asset")
		hashes+=("${BASH_REMATCH[2]}")
	fi
done <<< "$on_latest"

# "ahead" is GitHub's word for: this commit comes after that one.
for hash in $(printf '%s\n' "${hashes[@]}" | sort -u); do
	order="$(gh api "repos/$GH_REPO/compare/$hash...$commit" --jq .status)"
	if [ "$order" != ahead ]; then
		echo "${#files[@]} pictures of ${commit:0:7} are on $dated; $latest keeps the set of $hash, which is not older"
		exit 0
	fi
done

gh release upload "$latest" "${files[@]}" --clobber
for asset in "${older[@]}"; do
	gh release delete-asset "$latest" "$asset" --yes
done
echo "${#files[@]} pictures of ${commit:0:7} are on $latest and $dated"
