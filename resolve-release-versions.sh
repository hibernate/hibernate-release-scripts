#!/usr/bin/env -S bash -e

# Run from the project checkout. Print the release and development versions on
# one line, or nothing when a scheduled release should be skipped.
fail() { printf '%s\n' "$1" >&2; exit 1; }
scripts=$(dirname -- "${BASH_SOURCE[0]}")
project=${1:?Missing project}
BRANCH=${2:?Missing branch}
SCHEDULED=${3:?Missing scheduled flag}
VERSION_POLICY=${4:?Missing version policy}
RELEASE=${5:-}
JIRA_VERSION_PROJECT=${6:-}
current=$("$scripts/determine-current-version.sh" "$project")
snapshot='^([0-9]+\.[0-9]+)\.[0-9]+-SNAPSHOT$'
[[ "$current" =~ $snapshot ]] || fail "Expected an x.y.z-SNAPSHOT workspace version on $BRANCH, got [$current]."
family=${BASH_REMATCH[1]}
if [[ "$SCHEDULED" == true ]]; then
  [[ -z "$RELEASE" ]] || fail "Scheduled releases infer the release version. Omit the version input."
  # Tools follows the ORM dependency bump on Tuesdays; it can have
  # releasable commits while the corresponding ORM version is still unavailable.
  if [[ "$project" == tools ]]; then
    orm=$("$scripts/determine-property-value.sh" hibernate-orm.version)
    if ! [[ "$orm" =~ ^([0-9]+\.[0-9]+\.[0-9]+)(\.(Final|(Alpha|Beta|CR)[0-9]+))?$ ]]; then
      fail "Expected a released Hibernate ORM dependency, got [$orm]."
    fi
    if [[ "${BASH_REMATCH[1]}" != "${current%-SNAPSHOT}" ]]; then
      echo "Skipping Tools $current until its ORM dependency (hibernate-orm.version=$orm) matches." >&2
      exit 0
    fi
  else
    count=$("$scripts/count-releasable-commits.sh" "$project")
    [[ "$count" =~ ^[0-9]+$ ]] || fail "Expected a nonnegative integer from count-releasable-commits.sh for $project, got [$count]."
    if (( count == 0 )); then
      echo 'No releasable commits since the last release' >&2
      exit 0
    fi
  fi
fi
if [[ -z "$RELEASE" ]]; then
  RELEASE=$("$scripts/determine-release-version.sh" "$current")
  numeric=${RELEASE%.Final}
  if [[ "$SCHEDULED" != true ]]; then
    patch=${numeric##*.}
    if [[ "$BRANCH" != "$family" || "${numeric%.*}" != "$BRANCH" || ! "$patch" =~ ^[1-9][0-9]*$ ]]; then
      fail "Specify a release version. Only a patch release on its matching x.y branch can be inferred (branch $BRANCH, inferred $RELEASE)."
    fi
  fi
  if [[ "$VERSION_POLICY" == unqualified-stable ]]; then RELEASE=$numeric; fi
  echo "Inferred release version: $RELEASE" >&2
fi
base='[0-9]+\.[0-9]+'
stable='\.Final'
if [[ "$VERSION_POLICY" == unqualified-stable ]]; then
  stable=''
else
  [[ "$RELEASE" == "$family".* ]] || fail "Release version [$RELEASE] must belong to series $family (workspace version $current on $BRANCH)."
fi
pattern="^${base}([.]0[.](Alpha|Beta|CR)[0-9]+|[.][0-9]+${stable})$"
[[ "$RELEASE" =~ $pattern ]] || fail "Invalid release version [$RELEASE] for $project. Expected a stable version such as $family.1${stable//\\/} or a prerelease such as $family.0.CR1."
DEVELOPMENT=$("$scripts/determine-development-version.sh" "$RELEASE")
[[ "$DEVELOPMENT" =~ $snapshot ]] || fail "Expected an x.y.z-SNAPSHOT development version, got [$DEVELOPMENT]."
# Preparation already checks Jira versions for ORM, NoSQL, Search and Validator.
# ORM and NoSQL also require an unreleased Jira version before release preparation.
if [[ -n "$JIRA_VERSION_PROJECT" ]]; then
  "$scripts/determine-jira-version-id.sh" "$JIRA_VERSION_PROJECT" "${RELEASE%.Final}" >/dev/null
fi
printf '%s %s\n' "$RELEASE" "$DEVELOPMENT"
