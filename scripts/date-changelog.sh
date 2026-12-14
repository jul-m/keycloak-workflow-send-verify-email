#!/bin/bash
#
# Moves the [Unreleased] entries of CHANGELOG.md into a dated section for the version about to
# be released, and updates the link references. Run by ci.yml on a branch with a ready pull request, and
# pushed only if the tests pass, so the dated section is part of the merge that release.yml tags.
#
# Safe to run again: the version's section takes the current UTC date and the entries added since
# the previous run, so a second run on the same day leaves the file unchanged.
#
# Usage: date-changelog.sh <version> [replaced-version]
#   version          - e.g. 0.2.0
#   replaced-version - a version dated earlier on the branch but never released, whose section
#                      becomes <version>'s

set -euo pipefail

if [[ ! "${1:-}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
	echo "Usage: $0 <version> [replaced-version]" >&2
	exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 - "$SCRIPT_DIR/../CHANGELOG.md" "$(date -u +%F)" "$1" "${2:-}" <<'PY'
import pathlib
import re
import sys

file_path, today, version, replaced = sys.argv[1:]
path = pathlib.Path(file_path)
content = path.read_text()

links_start = re.search(r"^\[[^\]]+\]: ", content, re.MULTILINE)
if not links_start:
    raise SystemExit("No link references found in CHANGELOG.md")
text, links = content[:links_start.start()], content[links_start.start():]

# [preamble, heading, body, heading, body, ...]
parts = re.split(r"^(## \[.*)\n", text, flags=re.MULTILINE)
preamble = parts[0]
sections = [[heading, body.strip()] for heading, body in zip(parts[1::2], parts[2::2])]
if not sections or sections[0][0] != "## [Unreleased]":
    raise SystemExit("CHANGELOG.md must start with a '## [Unreleased]' section")


def find(number):
    return next((s for s in sections if s[0].startswith(f"## [{number}]")), None)


def subsections(body):
    pieces = re.split(r"^(### .*)\n", body, flags=re.MULTILINE)
    result = {"": pieces[0].strip()}
    for title, entries in zip(pieces[1::2], pieces[2::2]):
        result[title] = entries.strip()
    return result


def merge(old, new):
    merged = subsections(old)
    for title, entries in subsections(new).items():
        merged[title] = "\n".join(filter(None, [merged.get(title), entries]))
    return "\n\n".join(
        "\n\n".join(filter(None, [title, entries])) for title, entries in merged.items() if title or entries
    )


renamed = find(replaced) if replaced and not find(version) else None
if renamed:
    renamed[0] = renamed[0].replace(f"[{replaced}]", f"[{version}]", 1)
    links = re.sub(rf"^\[{re.escape(replaced)}\]: .*\n?", "", links, flags=re.MULTILINE)

pending = sections[0][1]
current = find(version)
if pending:
    if current:
        current[0] = f"## [{version}] - {today}"
        current[1] = merge(current[1], pending)
    else:
        sections.insert(1, [f"## [{version}] - {today}", pending])
    sections[0][1] = ""
elif current:
    current[0] = f"## [{version}] - {today}"

if find(version):
    base = re.search(r"^\[Unreleased\]: (\S+)/compare/", links, re.MULTILINE)
    if not base:
        raise SystemExit("No [Unreleased] compare link found in CHANGELOG.md")
    url = base.group(1)
    links = re.sub(
        r"^\[Unreleased\]: .*$", f"[Unreleased]: {url}/compare/v{version}...HEAD", links, flags=re.MULTILINE
    )
    if not re.search(rf"^\[{re.escape(version)}\]: ", links, re.MULTILINE):
        links = links.replace("\n", f"\n[{version}]: {url}/releases/tag/v{version}\n", 1)

body = "".join(f"{heading}\n\n{entries}\n\n" if entries else f"{heading}\n\n" for heading, entries in sections)
path.write_text(preamble + body + links)
PY
