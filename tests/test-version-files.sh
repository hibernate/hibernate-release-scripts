#!/usr/bin/env bash
set -euo pipefail
scripts=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
git init -q
git config user.name CI
git config user.email ci@example.org
touch gradlew
mkdir gradle
for file in gradle.properties version.txt gradle/version.properties; do
  case "$file" in
    gradle.properties) echo version=1 > "$file" ;;
    version.txt) echo 1 > "$file" ;;
    gradle/version.properties) echo projectVersion=1 > "$file" ;;
  esac
  git add -A && git commit -qm fixture
  [[ $("$scripts/determine-current-version.sh" fixture) == 1 ]]
  "$scripts/update-version.sh" -m update fixture 2
  [[ $("$scripts/determine-current-version.sh" fixture) == 2 ]]
  [[ $("$scripts/determine-current-version.sh" fixture HEAD^) == 1 ]]
  rm "$file"
done
touch version.txt gradle/version.properties
git add -A && git commit -qm ambiguous
if "$scripts/determine-current-version.sh" fixture || "$scripts/update-version.sh" -m update fixture 2; then exit 1; fi
git rm -q version.txt gradle/version.properties gradlew
git commit -qm missing
if "$scripts/determine-current-version.sh" fixture; then exit 1; fi
echo '<project><parent><version>3</version></parent></project>' > pom.xml
git add pom.xml && git commit -qm inherited
[[ $("$scripts/determine-current-version.sh" fixture) == 3 ]]
echo '<project/>' > pom.xml
git commit -qam malformed
if "$scripts/determine-current-version.sh" fixture; then exit 1; fi
