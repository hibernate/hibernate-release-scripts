#!/usr/bin/env -S bash -e

SCRIPTS_DIR="$(readlink -f ${BASH_SOURCE[0]} | xargs dirname)"

JIRA_KEY=$1
JIRA_VERSION=$2
WORKSPACE=${WORKSPACE:-'.'}

if [ -z "$JIRA_KEY" ]; then
	echo "ERROR: Jira key not supplied"
	exit 1
fi

if [ -z "$JIRA_VERSION" ]; then
	echo "ERROR: Jira version not supplied"
	exit 1
fi

# Jira's query matches substrings in both names and descriptions. Ask only for
# unreleased candidates, then require one exact name across the filtered pages.
start=0
version_id=
while :; do
  page=$(curl --retry 5 --fail --retry-all-errors -sSL --get \
    --data-urlencode 'status=unreleased' --data-urlencode "query=$JIRA_VERSION" \
    --data-urlencode "startAt=$start" \
    "https://hibernate.atlassian.net/rest/api/2/project/${JIRA_KEY}/version")
  matches=$(jq -r --arg version "$JIRA_VERSION" '
    .values[] | select(.name == $version and .released == false and .archived == false) | .id
  ' <<< "$page")
  if [[ -n "$matches" ]]; then
    if [[ -n "$version_id" || ! "$matches" =~ ^[0-9]+$ ]]; then
      echo "ERROR: Expected one unreleased Jira version named $JIRA_VERSION in $JIRA_KEY" >&2
      exit 1
    fi
    version_id=$matches
  fi
  if jq -e '.isLast == true' <<< "$page" >/dev/null; then break; fi
  start=$(jq -er --argjson start "$start" '(.startAt + (.values | length)) | select(. > $start)' <<< "$page")
done
if [[ -z "$version_id" ]]; then
  echo "ERROR: No unreleased Jira version named $JIRA_VERSION in $JIRA_KEY" >&2
  exit 1
fi
printf '%s\n' "$version_id"
