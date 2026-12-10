#!/usr/bin/env bash
# Exercise the round trip with both project notes files and extra staged content.
set -euo pipefail
scripts=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git init -qb main "$work/project"
cd "$work/project"
export GIT_AUTHOR_NAME=Author GIT_AUTHOR_EMAIL=author@example.org
export GIT_COMMITTER_NAME=Committer GIT_COMMITTER_EMAIL=committer@example.org
touch gradlew
echo 1.0.0-SNAPSHOT > version.txt
git add .
git commit -qm base
base=$(git rev-parse HEAD)
echo 1.0.0 > version.txt
git commit -qam release
stage=build/staging-deploy
mkdir -p "$stage/extra" "$stage/maven/org/example/sample/1.0.0"
touch "$stage/maven/org/example/sample/1.0.0/sample-1.0.0.pom"
echo payload > "$stage/extra/.index"
printf staged > "$stage/notes.md"
printf github > github_release_notes.md
printf general > release_notes.md
args=(migration-recipes main 1.0.0)
"$scripts/bundle-prepared-release.sh" "${args[@]}" 1.0.1-SNAPSHOT "$base" "$work/handoff"
[[ $(git log -1 --format='%an <%ae> / %cn <%ce>') == "Author <author@example.org> / Committer <committer@example.org>" ]]
[[ $(git for-each-ref --format='%(taggername) %(taggeremail)' refs/tags/1.0.0) == "Committer <committer@example.org>" ]]
git init -q "$work/publisher"
cd "$work/publisher"
git fetch -q "$work/project" "$base"
"$scripts/restore-prepared-release.sh" "${args[@]}" "$base" "$work/handoff" 1.0.1-SNAPSHOT
cmp "$work/project/$stage/extra/.index" "target/staging-deploy/extra/.index"
cmp "target/staging-deploy/notes.md" - <<'NOTES'
staged

github

general

Migration documentation: https://github.com/hibernate/hibernate-migration-recipes/tree/main/migrations
NOTES
