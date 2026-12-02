#!/usr/bin/env -S bash -e

SCRIPTS_DIR=$(dirname "$(realpath "$0")")
source "$SCRIPTS_DIR/utils.sh"
set -o pipefail

PROJECT=${1:?Missing project}
BRANCH=${2:?Missing release branch}
RELEASE_VERSION=${3:?Missing release version}
BASE_SHA=${4:?Missing selected project commit}
SOURCE=$(realpath -e "${5:?Missing handoff directory}")
DEVELOPMENT_VERSION=${6:?Missing development version}
PUBLICATION="$SOURCE/publication"

function fail() {
  echo "ERROR: $*" >&2
  exit 1
}

if [ -n "$(find "$SOURCE" -type l -print -quit)" ]; then
  fail "Symbolic link in release handoff"
fi
if [ "$PROJECT" != infra-gradle-plugin ]; then
  "$SCRIPTS_DIR/verify-staging.sh" "$PUBLICATION/maven" "$PROJECT" "$RELEASE_VERSION"
fi
TAG=$(release_tag "$PROJECT" "$RELEASE_VERSION")
git bundle verify "$SOURCE/commits.bundle"
git -c fetch.fsckObjects=true fetch --no-tags "$SOURCE/commits.bundle" \
  "refs/heads/$BRANCH:refs/prepared/head" "refs/tags/$TAG:refs/tags/$TAG"
if ! git merge-base --is-ancestor "$BASE_SHA" "$TAG^{commit}" ||
    [ "$(git rev-parse refs/prepared/head^)" != "$(git rev-parse "$TAG^{commit}")" ] ||
    [ "$(git rev-list --count --merges "$BASE_SHA..refs/prepared/head")" -ne 0 ]; then
  fail "Expected a linear release from $BASE_SHA through tag $TAG followed by one development commit"
fi

# The release build supplies the commits. Verify the versions and the
# handoff's relationship to the originally selected revision.
if [ "$("$SCRIPTS_DIR/determine-current-version.sh" "$PROJECT" "$TAG^{commit}")" != "$RELEASE_VERSION" ] ||
    [ "$("$SCRIPTS_DIR/determine-current-version.sh" "$PROJECT" refs/prepared/head)" != "$DEVELOPMENT_VERSION" ]; then
  fail "Expected $RELEASE_VERSION at $TAG and $DEVELOPMENT_VERSION at the prepared branch tip"
fi

# Set Git's HEAD and index for JReleaser while keeping the worktree empty.
git symbolic-ref HEAD "refs/heads/$BRANCH"
git reset --mixed refs/prepared/head
STAGING_DIRECTORY=$(release_staging_directory "$PROJECT")
mkdir -p "$STAGING_DIRECTORY"
if [ -d "$PUBLICATION" ]; then
  cp -R "$PUBLICATION/." "$STAGING_DIRECTORY/"
fi
