#!/bin/bash
#
# Single source of truth for the Keycloak versions the extension supports (the
# SUPPORTED_KC_VERSIONS array below). Invariants:
#   - One entry per supported minor, as a quoted full version (XX.Y.Z): the latest patch of that
#     minor that passed the tests. A patch release can break things, so each one is tested.
#   - The minors are contiguous (no gaps) and sorted ascending.
#   - The last entry MUST equal keycloak.version in pom.xml (scripts/check-pom-kc-versions-sync.sh).
#   - The single JAR is tested on every entry, in CI and on each release (scripts/build-tests.sh all).
#     A minor that becomes incompatible and can't be fixed is removed here rather than shipped
#     broken; removing a minor other than the lowest one requires also removing everything below
#     it, to keep the list gap-free.
#   - New patches and minors are proposed via a pull request by
#     .github/workflows/new-keycloak-version.yml, once the tests pass on them.
#
# Usage: kc-versions.sh [list|min|max|range|patches|max-patch|patch XX.Y]
#   list      - one supported minor per line (default)
#   min       - lowest supported minor
#   max       - highest supported minor
#   range     - human-readable summary, e.g. "26.4 - 26.7" or "26.7" for a single minor
#   patches   - one tested full version per line
#   max-patch - tested full version of the highest minor (pom.xml's keycloak.version)
#   patch     - tested full version of the given minor, nothing if it is not supported

set -euo pipefail

SUPPORTED_KC_VERSIONS=("26.7.5" "26.8.4")

list_patches() {
	printf '%s\n' "${SUPPORTED_KC_VERSIONS[@]}"
}

list_versions() {
	list_patches | cut -d. -f1,2
}

COMMAND="${1:-list}"

case "$COMMAND" in
	list)
		list_versions
		;;
	min)
		list_versions | head -n1
		;;
	max)
		list_versions | tail -n1
		;;
	range)
		versions="$(list_versions)"
		count=$(printf '%s\n' "$versions" | wc -l | tr -d ' ')
		min=$(printf '%s\n' "$versions" | head -n1)
		max=$(printf '%s\n' "$versions" | tail -n1)
		if [[ "$count" -le 1 ]]; then
			echo "$max"
		else
			echo "$min - $max"
		fi
		;;
	patches)
		list_patches
		;;
	max-patch)
		list_patches | tail -n1
		;;
	patch)
		list_patches | awk -F. -v minor="${2:-}" '$1 "." $2 == minor'
		;;
	*)
		echo "Usage: $0 [list|min|max|range|patches|max-patch|patch XX.Y]" >&2
		exit 2
		;;
esac
