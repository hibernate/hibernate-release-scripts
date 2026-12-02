#!/usr/bin/env -S bash -e

SCRIPTS_DIR=$(dirname "$(realpath "$0")")
source "$SCRIPTS_DIR/utils.sh"

PROJECT=${1:?Missing project}
BRANCH=${2:?Missing branch}
RELEASE_VERSION=${3:?Missing release version}
DEVELOPMENT_VERSION=${4:?Missing development version}
BASE_SHA=${5:?Missing selected project commit}
DESTINATION=${6:?Missing handoff directory}

TAG=$(release_tag "$PROJECT" "$RELEASE_VERSION")
git tag -a "$TAG" -m "Release $RELEASE_VERSION"
"$SCRIPTS_DIR/update-version.sh" -m "[Jenkins release job] Preparing next development iteration" "$PROJECT" "$DEVELOPMENT_VERSION"

PUBLICATION="$DESTINATION/publication"
mkdir -p "$PUBLICATION"
git bundle create "$DESTINATION/commits.bundle" "refs/heads/$BRANCH" "refs/tags/$TAG" "^$BASE_SHA"
STAGING_DIRECTORY=$(release_staging_directory "$PROJECT")
# Plugin Portal-only releases can have no staging directory.
if [ -d "$STAGING_DIRECTORY" ] || [ "$PROJECT" != infra-gradle-plugin ]; then
  cp -R "$STAGING_DIRECTORY/." "$PUBLICATION/"
fi
if [ -f build/hibernate.org/series.yml ]; then
  cp build/hibernate.org/series.yml "$DESTINATION/series.yml"
fi
# The publisher prepends maintainer highlights. Keep staged notes first, then
# GitHub-specific notes, general release notes, and finally the migration link.
notes="$PUBLICATION/notes.md"
if [ -L "$notes" ]; then
  echo "Expected a regular file for staged release notes" >&2
  exit 1
fi
for source in github_release_notes.md release_notes.md; do
  if [ -s "$source" ]; then
    if [ -s "$notes" ]; then printf '\n\n' >> "$notes"; fi
    cat "$source" >> "$notes"
  fi
done
if [ "$PROJECT" == migration-recipes ]; then
  if [ -s "$notes" ]; then printf '\n\n' >> "$notes"; fi
  printf 'Migration documentation: https://github.com/hibernate/hibernate-migration-recipes/tree/%s/migrations\n' "$BRANCH" >> "$notes"
fi
