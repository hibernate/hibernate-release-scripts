#!/usr/bin/env -S bash -e

PROJECT=${1:?Missing project}
REF=${2:-HEAD}
WORKSPACE=${WORKSPACE:-.}
set -o pipefail
source "$(dirname "$(realpath "$0")")/utils.sh"
cd "$WORKSPACE"

# The publisher checks both the release tag and the next-development commit.
# Read each revision directly from Git: running Gradle or Maven here would execute
# project build logic on a runner with access to publishing credentials.
file=$(project_version_file "$REF")
read_version() {
  case "$file" in
    version.txt) cat ;;
    gradle/version.properties) sed -nE 's/^(hibernateVersion|projectVersion)=//p' ;;
    gradle.properties) sed -n 's/^version=//p' ;;
    pom.xml) yq -p xml -er '.project.version // .project.parent.version' ;;
  esac
}
if ! version=$(git show "$REF:$file" | read_version) || ! [[ "$version" =~ ^[^[:space:]]+$ ]]; then
  echo "Expected one nonempty version in $PROJECT at $REF:$file" >&2
  exit 1
fi
printf '%s\n' "$version"
