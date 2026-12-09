#!/usr/bin/env bash
set -euo pipefail

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cp "$source_dir"/{resolve-release-versions,determine-release-version,determine-development-version}.sh "$work"
cd "$work"

stub() {
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$1"
  chmod +x "$1"
}
stub determine-current-version.sh 'printf "%s\n" "$TEST_CURRENT"'
stub count-releasable-commits.sh 'printf "%s\n" "$TEST_COUNT"'
stub determine-property-value.sh 'printf "%s\n" "$TEST_ORM"'
stub determine-jira-version-id.sh '[[ "$1:$2" == "$TEST_JIRA" ]]'

export TEST_CURRENT=7.4.1-SNAPSHOT TEST_COUNT=1 TEST_JIRA=HHH:7.4.1

expect() {
  local expected=$1 actual
  shift
  if ! actual=$(./resolve-release-versions.sh "$@" 2>stderr) || [[ "$actual" != "$expected" ]]; then
    printf 'Expected [%s], got [%s] for %s\n' "$expected" "$actual" "$*" >&2
    cat stderr >&2
    exit 1
  fi
}

reject() {
  local actual
  if actual=$(./resolve-release-versions.sh "$@" 2>stderr) || [[ -n "$actual" ]]; then
    printf 'Expected failure with empty stdout for %s, got [%s]\n' "$*" "$actual" >&2
    exit 1
  fi
}

expect '7.4.1.Final 7.4.2-SNAPSHOT' orm 7.4 false final-stable
expect '7.4.1 7.4.2-SNAPSHOT' orm 7.4 false unqualified-stable
expect '7.4.0.Beta1 7.4.0-SNAPSHOT' orm main false final-stable 7.4.0.Beta1
expect '7.4.1.Final 7.4.2-SNAPSHOT' orm 7.4 false final-stable '' HHH

for scheduled in false true; do
  expect '7.4.1.Final 7.4.2-SNAPSHOT' orm main "$scheduled" final-stable
  TEST_CURRENT=6.1.6-SNAPSHOT expect '6.1.6 6.1.7-SNAPSHOT' theme main "$scheduled" unqualified-stable
  TEST_CURRENT=7.4.0-SNAPSHOT reject orm main "$scheduled" final-stable
  reject orm 7.3 "$scheduled" final-stable
  reject orm wip/7.4 "$scheduled" final-stable
done
TEST_CURRENT=7.4.0-SNAPSHOT reject orm 7.4 false final-stable
reject orm 7.4 false final-stable 7.3.1.Final
reject orm 7.4 false final-stable 7.4.1
reject orm 7.4 true final-stable 7.4.1.Final
TEST_JIRA='' reject orm 7.4 false final-stable '' HHH

expect '7.4.1.Final 7.4.2-SNAPSHOT' orm 7.4 true final-stable
TEST_COUNT=0 expect '' orm 7.4 true final-stable
TEST_ORM=7.4.0.Final expect '' tools 7.4 true final-stable
TEST_ORM=7.4.1.Final expect '7.4.1.Final 7.4.2-SNAPSHOT' tools 7.4 true final-stable

printf 'Release version tests passed\n'
