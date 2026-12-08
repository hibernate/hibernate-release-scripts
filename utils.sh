#!/usr/bin/env -S bash -e
# To be sourced from other scripts. Tip: use the following lines to source it independently from the PWD,
# provided your script is in the same directory as this one:
#     SCRIPTS_DIR="$(readlink -f ${BASH_SOURCE[0]} | xargs dirname)"
#     source "$SCRIPTS_DIR/utils.sh"

function release_tag() {
  case "$1" in
    orm|nosql|reactive) echo "${2%.Final}" ;;
    *) echo "$2" ;;
  esac
}

function release_staging_directory() {
  case "$1" in
    reactive|models|accessor|migration-recipes) echo "build/staging-deploy" ;;
    *) echo "target/staging-deploy" ;;
  esac
}

function release_jreleaser_config() {
  # The publisher uses only the configuration from the release-scripts checkout.
  case "$1" in
    reactive|models|accessor|migration-recipes)
      echo "$SCRIPTS_DIR/jreleaser/configuration/jreleaser_alternative.yml"
      ;;
    infra-gradle-plugin)
      echo "$SCRIPTS_DIR/jreleaser/configuration/jreleaser_no_central.yml"
      ;;
    *)
      echo "$SCRIPTS_DIR/jreleaser/configuration/jreleaser.yml"
      ;;
  esac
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
