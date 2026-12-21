#!/usr/bin/env bash
# Before and after pictures on a pull request that changes the look (issue
# #2793, the first half of #2516; DEV-6, DEV-8, DEV-10, GFX-1).
#
# CI draws the six release pictures (tools/release_pictures.sh) from the pull
# request's code in a job that can only read. A second job, which has the write
# token and runs only main's code, hands the files to `accept` and then
# `publish`. Pictures live as assets of the one prerelease `pr-pictures`, named
# pr<number>-<place>-<hash>.png, so nothing enters the repository's history;
# `clean` removes those of pull requests closed more than 30 days ago.
#
# Usage:
#   tools/pr_release_pictures.sh touches-look
#       Changed file names on stdin. Prints look=true when one is part of the
#       game outside its unit tests, or a tool that draws the pictures.
#   tools/pr_release_pictures.sh accept <given> <out> <head-sha>
#       Copies to <out> only the files of <given> named <place>-<short hash>.png
#       for a listed place, that are plain files, PNGs and at most
#       PR_PICTURES_MAX_BYTES (default 5 MB). Names every refused file; fails
#       when none is left.
#   tools/pr_release_pictures.sh publish <pictures> <pr-number> <head-sha>
#       Compares each picture with main-latest's of the same place, uploads the
#       pairs that differ and writes or edits the pull request's one comment.
#   tools/pr_release_pictures.sh clean <now, seconds since 1970>
# publish and clean need gh, with GH_TOKEN and GH_REPO set.
# MELTDOWN_PICTURES_LIST: as in tools/release_pictures.sh.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
release="pr-pictures"
latest="${RELEASE_TAG:-main-latest}"
max_bytes="${PR_PICTURES_MAX_BYTES:-5242880}"
# The first line of the comment, to find it again on the next push.
marker='<!-- meltdown-pr-pictures -->'
keep_days=30

usage() {
	echo "Usage: $0 touches-look | accept <given> <out> <head-sha> | publish <pictures> <pr-number> <head-sha> | clean <now>" >&2
	exit 2
}

places() { "$root/tools/release_pictures.sh" list | cut -f 1; }

short_of() {
	if ! [[ "$1" =~ ^[0-9a-f]{40}$ ]]; then
		echo "pr_release_pictures: the commit must be 40 hexadecimal characters, got '$1'" >&2
		exit 2
	fi
	echo "${1:0:7}"
}

touches_look() {
	local file look=false
	while IFS= read -r file; do
		case "$file" in
			game/tests/*) ;;
			game/*|tools/draw_release_pictures.sh|tools/release_pictures.sh|tools/xr_smoke_image/*) look=true ;;
		esac
	done
	echo "look=$look"
}

is_png() {
	[ "$(head -c 8 "$1" | od -An -tx1 | tr -d ' \n')" = 89504e470d0a1a0a ]
}

accept() {
	local given="$1" out="$2" short path name size kept=0
	short="$(short_of "$3")"
	local pattern
	pattern="^($(places | paste -sd '|' -))-$short\.png$"
	mkdir -p "$out"
	shopt -s nullglob dotglob
	for path in "$given"/*; do
		name="$(basename "$path")"
		if [ -L "$path" ] || [ ! -f "$path" ]; then
			echo "pr_release_pictures: refused $name: not a plain file" >&2
		elif ! [[ "$name" =~ $pattern ]]; then
			echo "pr_release_pictures: refused $name: not a place's name with $short" >&2
		elif ! is_png "$path"; then
			echo "pr_release_pictures: refused $name: not a PNG" >&2
		elif size="$(stat -c %s "$path")" && [ "$size" -gt "$max_bytes" ]; then
			echo "pr_release_pictures: refused $name: $size bytes, over $max_bytes" >&2
		else
			cp "$path" "$out/$name"
			kept=$((kept + 1))
		fi
	done
	echo "$kept pictures accepted"
	[ "$kept" -gt 0 ]
}

url() { echo "${GITHUB_SERVER_URL:-https://github.com}/$GH_REPO/releases/download/$release/$1"; }

publish() {
	local pictures="$1" pr="$2" short
	short="$(short_of "$3")"
	[[ "$pr" =~ ^[0-9]+$ ]] || usage
	local work
	work="$(mktemp -d)"
	# shellcheck disable=SC2064 # The folder is known now.
	trap "rm -rf '$work'" EXIT
	mkdir "$work/main" "$work/up"
	local on_latest
	on_latest="$(gh release view "$latest" --json assets --jq '.assets[].name')"

	local place old new why changed="" missing="" unchanged="" undrawn=""
	while IFS= read -r place; do
		new="$pictures/$place-$short.png"
		if [ ! -f "$new" ]; then
			undrawn+="${undrawn:+, }$place"
			continue
		fi
		old="$(grep -E "^$place-[0-9a-f]{7}\.png$" <<< "$on_latest" | head -n 1 || true)"
		if [ -z "$old" ]; then
			cp "$new" "$work/up/pr$pr-$place-$short.png"
			missing+="$place "
			continue
		fi
		gh release download "$latest" --pattern "$old" --dir "$work/main"
		if why="$(python3 "$root/tools/compare_pictures.py" "$work/main/$old" "$new")"; then
			unchanged+="${unchanged:+, }$place"
		else
			why="${why#differs: }"
			# A picture the script cannot read is shown, not hidden.
			[ -n "$why" ] || why="could not be compared"
			cp "$new" "$work/up/pr$pr-$place-$short.png"
			cp "$work/main/$old" "$work/up/pr$pr-$place-main-${old: -11:7}.png"
			changed+="$place:${old: -11:7}:$why"$'\n'
		fi
	done < <(places)

	if ! gh release view "$release" > /dev/null 2>&1; then
		gh release create "$release" --prerelease --target main --title "Pictures of pull requests" \
			--notes "Before and after pictures posted on pull requests that change the look (issue #2793). Removed 30 days after their pull request closes. Not a build to install."
	fi
	shopt -s nullglob
	local uploads=("$work/up"/*.png)
	if [ "${#uploads[@]}" -gt 0 ]; then
		gh release upload "$release" "${uploads[@]}" --clobber
	fi
	# An earlier push's pictures of this pull request are no longer shown.
	local asset
	while IFS= read -r asset; do
		if [[ "$asset" == "pr$pr-"* ]] && [ ! -f "$work/up/$asset" ]; then
			gh release delete-asset "$release" "$asset" --yes
		fi
	done < <(gh release view "$release" --json assets --jq '.assets[].name')

	local body="$work/comment.md" hash reason
	{
		echo "$marker"
		echo "### Pictures of this pull request"
		echo
		echo "The six release pictures drawn from $short (merged with main), beside the newest main build's. Only places that look different are shown."
		while IFS=: read -r place hash reason; do
			[ -n "$place" ] || continue
			echo
			echo "**$place**: $reason (main $hash, left; this pull request, right)"
			echo
			echo "| main $hash | $short |"
			echo "| --- | --- |"
			echo "| ![$place on main]($(url "pr$pr-$place-main-$hash.png")) | ![$place on $short]($(url "pr$pr-$place-$short.png")) |"
		done <<< "$changed"
		for place in $missing; do
			echo
			echo "**$place**: main-latest has no picture of this place to compare with."
			echo
			echo "![$place on $short]($(url "pr$pr-$place-$short.png"))"
		done
		echo
		if [ -z "$changed" ] && [ -z "$missing" ]; then
			echo "No place looks different from main."
		fi
		[ -z "$unchanged" ] || echo "Did not change: $unchanged."
		[ -z "$undrawn" ] || echo "Not drawn or not accepted: $undrawn."
	} > "$body"

	local page=1 id="" lines
	while [ -z "$id" ] && [ "$page" -le 10 ]; do
		lines="$(gh api "repos/$GH_REPO/issues/$pr/comments?per_page=100&page=$page" \
			--jq ".[] | [.id, (.body | startswith(\"$marker\"))] | @tsv")"
		[ -n "$lines" ] || break
		id="$(awk -F '\t' '$2 == "true" { print $1; exit }' <<< "$lines")"
		page=$((page + 1))
	done
	if [ -n "$id" ]; then
		gh api -X PATCH "repos/$GH_REPO/issues/comments/$id" -F "body=@$body" > /dev/null
		echo "Edited comment $id on #$pr"
	else
		gh api -X POST "repos/$GH_REPO/issues/$pr/comments" -F "body=@$body" > /dev/null
		echo "Commented on #$pr"
	fi
}

clean() {
	local now="$1" asset number closed age
	[[ "$now" =~ ^[0-9]+$ ]] || usage
	gh release view "$release" > /dev/null 2>&1 || { echo "No $release release"; return 0; }
	local assets numbers
	assets="$(gh release view "$release" --json assets --jq '.assets[].name')"
	numbers="$(sed -n -E 's/^pr([0-9]+)-.*/\1/p' <<< "$assets" | sort -un)"
	for number in $numbers; do
		closed="$(gh api "repos/$GH_REPO/pulls/$number" --jq '.closed_at // ""')"
		[ -n "$closed" ] || continue
		age=$(( (now - $(date -u -d "$closed" +%s)) / 86400 ))
		[ "$age" -gt "$keep_days" ] || continue
		while IFS= read -r asset; do
			if [[ "$asset" == "pr$number-"* ]]; then
				gh release delete-asset "$release" "$asset" --yes
				echo "Removed $asset: #$number closed $age days ago"
			fi
		done <<< "$assets"
	done
}

case "${1:-}" in
	touches-look) [ "$#" -eq 1 ] || usage; touches_look ;;
	accept) [ "$#" -eq 4 ] || usage; accept "$2" "$3" "$4" ;;
	publish) [ "$#" -eq 4 ] || usage; publish "$2" "$3" "$4" ;;
	clean) [ "$#" -eq 2 ] || usage; clean "$2" ;;
	*) usage ;;
esac
