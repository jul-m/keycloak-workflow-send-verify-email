#!/bin/bash
#
# Fails if pom.xml's build version (keycloak.version) differs from the last entry of
# kc-versions.sh: the JAR is compiled against the latest tested patch of the highest minor.
#
# Usage: check-pom-kc-versions-sync.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
POM_FILE="$REPO_ROOT/pom.xml"

POM_PATCH=$(grep -m1 -oE '<keycloak\.version>[0-9]+\.[0-9]+\.[0-9]+</keycloak\.version>' "$POM_FILE" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
KC_MAX="$("$SCRIPT_DIR/kc-versions.sh" max-patch)"

if [[ "$POM_PATCH" != "$KC_MAX" ]]; then
	echo "::error::pom.xml targets Keycloak $POM_PATCH but kc-versions.sh's latest entry is $KC_MAX - keep them in sync." >&2
	exit 1
fi

echo "pom.xml build version matches kc-versions.sh's latest entry ($KC_MAX)."
