#!/usr/bin/env -S bash -e
# To be sourced from other scripts. Tip: use the following lines to source it independently from the PWD,
# provided your script is in the same directory as this one:
#     SCRIPTS_DIR="$(readlink -f ${BASH_SOURCE[0]} | xargs dirname)"
#     source "$SCRIPTS_DIR/utils.sh"

# Older wrappers can ignore MAVEN_ARGS, and Maven 3.5.2 lacks --no-transfer-progress.
# Batch mode routes transfer messages through this logger; keep the rest of the build at INFO.
function run_maven() {
  ./mvnw --batch-mode -Dorg.slf4j.simpleLogger.log.org.apache.maven.cli.transfer.Slf4jMavenTransferListener=warn "$@"
}

function require_release_identity() {
  : "${GIT_AUTHOR_NAME:?Set the release commit author name}"
  : "${GIT_AUTHOR_EMAIL:?Set the release commit author email}"
  : "${GIT_COMMITTER_NAME:?Set the release committer and tagger name}"
  : "${GIT_COMMITTER_EMAIL:?Set the release committer and tagger email}"
}

# These IDs select project-specific behavior in the release scripts.
function check_release_project() {
  case "$1" in
    orm|nosql|reactive|search|validator|ogm|tools|models|accessor|hcann|localcache|migration-recipes|infra-extensions|infra-theme|infra-develocity|infra-gradle-plugin) ;;
    *) echo "ERROR: Unknown release scripts project: $1" >&2; return 1 ;;
  esac
}

function release_tag() {
  if [[ ${TAG_STRIP_FINAL:-false} == true ]]; then
    echo "${1%.Final}"
  else
    echo "$1"
  fi
}

# Inspect the completed build. Even Gradle projects can use either layout.
function release_staging_directory() {
  local dir found=
  for dir in build/staging-deploy target/staging-deploy; do
    [[ -d "$dir" ]] || continue
    if [[ -n "$found" ]]; then
      echo "Ambiguous release staging: both $found and $dir exist" >&2
      return 1
    fi
    found=$dir
  done
  if [[ -z "$found" && ${MAVEN_CENTRAL:-true} == true ]]; then
    echo "Missing build/staging-deploy or target/staging-deploy" >&2
    return 1
  fi
  echo "$found"
}

# The reader also runs in a publisher with no checked-out project files.
function project_version_file() {
  local ref=$1 files
  files=$(git ls-tree -r --name-only "$ref" -- version.txt gradle/version.properties) || return 1
  case "$files" in
    *$'\n'*) echo "Both version.txt and gradle/version.properties exist at $ref" >&2; return 1 ;;
    ?*) echo "$files" ;;
    *)
      if git cat-file -e "$ref:gradlew" 2>/dev/null && git cat-file -e "$ref:gradle.properties" 2>/dev/null; then
        echo gradle.properties
      elif git cat-file -e "$ref:pom.xml" 2>/dev/null; then
        echo pom.xml
      else
        echo "No supported version file at $ref" >&2
        return 1
      fi ;;
  esac
}
