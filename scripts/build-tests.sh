#!/bin/bash
#
# Builds and validates the extension against Keycloak.
#
# Usage: build-tests.sh [--jar <file>] [keycloak-minor-version|all] [maven-args...]
#   (none)                 - `mvn clean verify` against the Keycloak version pom.xml declares.
#   keycloak-minor-version - e.g. "26.5": compiles the sources against that version and tests them.
#                            Versions not (yet) listed in kc-versions.sh are accepted (a warning is
#                            printed), to try a new Keycloak release as a candidate.
#   all                    - builds the JAR once, then runs the whole test suite with that same file
#                            on every version listed in kc-versions.sh, stopping at the first
#                            failure. target/ ends up holding the tested JAR, which is the one
#                            release.yml publishes.
#   --jar <file>           - tests an already built JAR (e.g. a released one) instead of building
#                            one, on the given version or on all of them.
#   maven-args             - extra arguments passed through to Maven as-is, e.g.
#                             -Dproject-version=0.2.0 -Drevision=0.2.0 (or 0.2.0-rc.1 for a
#                             pre-release)
#
# Keycloak's test-framework starts the server. To run it on a JAR, the JAR's classes are put in
# target/classes and the main sources are not compiled.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

JAR=""
if [[ "${1:-}" == "--jar" ]]; then
	if [[ ! -f "${2:-}" ]]; then
		echo "--jar needs an existing file, got: '${2:-}'" >&2
		exit 2
	fi
	JAR="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
	shift 2
fi
cd "$REPO_ROOT"

VERSION="${1:-}"
MAVEN_ARGS=()
if (( $# > 1 )); then
	MAVEN_ARGS=("${@:2}")
fi

# "${MAVEN_ARGS[@]+...}" keeps an empty array usable with `set -u` on the bash 3.2 of macOS.
maven() {
	mvn --batch-mode --no-transfer-progress "$@" ${MAVEN_ARGS[@]+"${MAVEN_ARGS[@]}"}
}

if [[ -n "$VERSION" && "$VERSION" != "all" && ! "$VERSION" =~ ^[0-9]+\.[0-9]+$ ]]; then
	echo "Invalid Keycloak version: $VERSION (expected format: XX.Y, or \"all\")" >&2
	exit 2
fi
if [[ -n "$JAR" && -z "$VERSION" ]]; then
	echo "--jar needs a Keycloak version (XX.Y) or \"all\"" >&2
	exit 2
fi

# No pipe: with pipefail, `grep -q` closing it early would report a listed version as missing.
if [[ -n "$VERSION" && "$VERSION" != "all" ]] &&
	! grep -qx "$VERSION" <<<"$("$SCRIPT_DIR/kc-versions.sh" list)"; then
	echo "Warning: Keycloak $VERSION is not listed in kc-versions.sh - testing it as a candidate." >&2
fi

if [[ -z "$JAR" && "$VERSION" != "all" ]]; then
	if [[ -z "$VERSION" ]]; then
		maven clean verify
	else
		# The .0 patch is the first release of a minor, so it always exists.
		maven clean verify -Dkeycloak.version="${VERSION}.0"
	fi
	exit 0
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
mkdir "$WORK_DIR/jar" "$WORK_DIR/content"

built_here=false
if [[ -z "$JAR" ]]; then
	echo "== Building the JAR =="
	maven --quiet clean package -DskipTests
	JAR="$(echo target/*.jar)"
	built_here=true
fi
cp "$JAR" "$WORK_DIR/jar/"
JAR="$WORK_DIR/jar/$(basename "$JAR")"
unzip -q "$JAR" -d "$WORK_DIR/content"

versions="$VERSION"
if [[ "$VERSION" == "all" ]]; then
	versions="$("$SCRIPT_DIR/kc-versions.sh" list)"
fi

for kc_version in $versions; do
	echo "== Testing $(basename "$JAR") on Keycloak $kc_version =="
	maven --quiet clean
	mkdir -p target/classes
	cp -R "$WORK_DIR/content/." target/classes/
	maven verify -Dkeycloak.version="${kc_version}.0" -Dmaven.main.skip=true -Dmaven.resources.skip=true

	# Fails if the build replaced any file of the JAR, so that what passed is what was given.
	while IFS= read -r file; do
		if ! cmp -s "$WORK_DIR/content/$file" "target/classes/$file"; then
			echo "The tests did not run on the given JAR: target/classes/$file differs." >&2
			exit 1
		fi
	done < <(cd "$WORK_DIR/content" && find . -type f \( -name '*.class' -o -path './META-INF/services/*' \))
done

# The last run repackaged the JAR: put back the very file that was tested.
if [[ "$built_here" == true ]]; then
	cp "$JAR" target/
fi
