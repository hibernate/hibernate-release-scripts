#!/usr/bin/env -S bash -e

BRANCH=${1:?Missing release branch}
TAG=${2:?Missing release tag}
BASE_SHA=${3:?Missing selected project commit}
DRY_RUN=${4:?Missing dry-run flag}
BRANCH_REF="refs/heads/$BRANCH"
TAG_REF="refs/tags/$TAG"

git check-ref-format "$BRANCH_REF"
git check-ref-format "$TAG_REF"
if ! git merge-base --is-ancestor "$BASE_SHA" "$TAG_REF^{commit}" ||
    [ "$(git rev-parse HEAD^)" != "$(git rev-parse "$TAG_REF^{commit}")" ]; then
  echo "ERROR: Expected the tagged release on top of $BASE_SHA followed by one development commit" >&2
  exit 1
fi

REMOTE_REFS=$(git ls-remote --refs origin "$BRANCH_REF" "$TAG_REF")
REMOTE_BRANCH=$(awk -v ref="$BRANCH_REF" '$2 == ref {print $1}' <<< "$REMOTE_REFS")
REMOTE_TAG=$(awk -v ref="$TAG_REF" '$2 == ref {print $1}' <<< "$REMOTE_REFS")
# A retry may already have pushed exactly this pair of refs.
if [ "$REMOTE_BRANCH" == "$(git rev-parse HEAD)" ] && [ "$REMOTE_TAG" == "$(git rev-parse "$TAG_REF")" ]; then
  exit 0
fi
if [ "$REMOTE_BRANCH" != "$BASE_SHA" ] || [ -n "$REMOTE_TAG" ]; then
  echo "ERROR: Expected $BRANCH_REF at $BASE_SHA with $TAG_REF absent. Check the branch and tag before retrying." >&2
  exit 1
fi
if [ "$DRY_RUN" = true ]; then
  echo "Dry run: verified prepared refs; skipping git push."
  exit 0
elif [ "$DRY_RUN" != false ]; then
  echo "ERROR: Invalid dry-run flag [$DRY_RUN]" >&2
  exit 1
fi

# The server checks both leases in the same transaction. A ref change after
# ls-remote must still stop the release before the GitHub release is created.
git push --atomic --force-with-lease="$BRANCH_REF:$BASE_SHA" --force-with-lease="$TAG_REF:" \
    origin "HEAD:$BRANCH_REF" "$TAG_REF:$TAG_REF"
