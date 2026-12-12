#!/usr/bin/env bash
# Guards the version baked into a release build. The in-app update check reads
# SOUNDWAVE_VERSION, so a missing or drifting value would show a wrong update.
#
# Usage: verify_release_version.sh <version> <pubspec-version> <auto-bumped>
#
#   version         value passed as --dart-define=SOUNDWAVE_VERSION
#   pubspec-version version from pubspec.yaml, before the release commit
#   auto-bumped     "true" when the workflow chose the patch bump itself
#
# Exit 0 when the versions agree, or when auto-bumped is true and version is
# exactly one patch above pubspec-version. Exit 1 otherwise.

set -euo pipefail

version="${1:-}"
pubspec="${2:-}"
auto_bumped="${3:-false}"

fail() {
  echo "::error::$1" >&2
  echo "release version check failed: $1" >&2
  exit 1
}

[ -n "$version" ] || fail "SOUNDWAVE_VERSION is missing"
[ -n "$pubspec" ] || fail "pubspec.yaml has no version"

if [ "$version" = "$pubspec" ]; then
  echo "SOUNDWAVE_VERSION $version matches pubspec.yaml"
  exit 0
fi

if [ "$auto_bumped" = "true" ]; then
  core="${pubspec%%+*}"
  IFS=. read -r major minor patch <<< "$core"
  case "${patch:-}" in
    ''|*[!0-9]*) fail "cannot bump non-numeric version $pubspec" ;;
  esac
  expected="${major}.${minor}.$((patch + 1))"
  if [ "$version" = "$expected" ]; then
    echo "SOUNDWAVE_VERSION $version is the automatic patch bump from $pubspec"
    exit 0
  fi
  fail "SOUNDWAVE_VERSION ($version) is not the expected patch bump ($expected) from pubspec.yaml ($pubspec)"
fi

fail "SOUNDWAVE_VERSION ($version) does not match pubspec.yaml ($pubspec)"
