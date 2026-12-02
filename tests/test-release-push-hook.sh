#!/usr/bin/env bash
set -euo pipefail

scripts=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
git init -q --bare "$work/remote"
git init -q -b main "$work/project"
cd "$work/project"
git config user.name Test
git config user.email test@example.org
git remote add origin "$work/remote"
git commit -q --allow-empty -m Base
git push -q origin main
export RELEASE_BASE_SHA=$(git rev-parse HEAD)
git commit -q --allow-empty -m Release
git tag 1.0.0
git commit -q --allow-empty -m Development

export RELEASE_PUSH_SCRIPT="$scripts/push-prepared-release.sh"
export RELEASE_PUSH_BRANCH=main RELEASE_PUSH_TAG=1.0.0
# Execute the configured hooks: passing a literal false here once pushed during a dry run.
for config in jreleaser jreleaser_alternative jreleaser_no_central; do
  hook=$(sed -n "s/^        run: '\(.*RELEASE_PUSH_SCRIPT.*\)'$/\1/p" "$scripts/jreleaser/configuration/$config.yml")
  test -n "$hook"
  RELEASE_PUSH_DRY_RUN=true sh -ec "$hook"
  test "$(git --git-dir="$work/remote" rev-parse main)" = "$RELEASE_BASE_SHA"
  if git --git-dir="$work/remote" show-ref --verify --quiet refs/tags/1.0.0; then
    exit 1
  fi
done
RELEASE_PUSH_DRY_RUN=false sh -ec "$hook"
test "$(git --git-dir="$work/remote" rev-parse main)" = "$(git rev-parse HEAD)"
test "$(git --git-dir="$work/remote" rev-parse refs/tags/1.0.0)" = "$(git rev-parse 1.0.0)"
