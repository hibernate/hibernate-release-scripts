#!/usr/bin/env -S bash -e

function usage() {
  echo "Usage:"
  echo
  echo "  $0 --deployment-id-file=<file> [options] <project> <release_version> <development_version> <branch>"
  echo
  echo "    <project>                One of [search,validator,ogm,orm,nosql,reactive,tools,hcann,localcache,infra-*]"
  echo "    <release_version>        The version to release (e.g. 6.0.1.Final)"
  echo "    <development_version>    The new version after the release (e.g. 6.0.2-SNAPSHOT)"
  echo "    <branch>                 The branch we want to release"
  echo
  echo "  Options"
  echo
  echo "    -h            Show this help and exit."
  echo "    -d            Dry run; do not push, deploy or publish anything."
  echo "    --deployment-id-file=<file>  Required. Written only when a Central deployment is staged."
}

function needs_arg() { if [ -z "$OPTARG" ]; then die "No arg for --$opt option"; fi; }

#--------------------------------------------
# Option parsing

DRY_RUN=false
NOTES_FILE=""
DEPLOYMENT_ID_FILE=""

while getopts 'djh-:' opt; do
  if [ "$opt" = "-" ]; then
    # long option: reformulate opt and OPTARG
    #     - extract long option name
    opt="${OPTARG%%=*}"
    #     - extract long option argument (may be empty)
    OPTARG="${OPTARG#"$opt"}"
    #     - remove assigning `=`
    OPTARG="${OPTARG#=}"
  fi
  case "$opt" in
  h)
    usage
    exit 0
    ;;
  j)
    # Accepted for compatibility with existing workflow revisions.
    :
    ;;
  d)
    # Dry run
    echo "DRY RUN: will not push/deploy/publish anything."
    DRY_RUN=true
    export JRELEASER_DRY_RUN=true
    ;;
  notes)
    needs_arg
    NOTES_FILE="$OPTARG"
    echo "Using external notes file: $NOTES_FILE"
    ;;
  deployment-id-file)
    DEPLOYMENT_ID_FILE=${OPTARG:?Missing deployment ID output file}
    ;;
  *)
    usage
    exit 1
    ;;
  esac
done

shift $((OPTIND - 1))
: "${DEPLOYMENT_ID_FILE:?Supply --deployment-id-file=<file>}"

SCRIPTS_DIR="$(readlink -f ${BASH_SOURCE[0]} | xargs dirname)"

PROJECT=$1
RELEASE_VERSION=$2
DEVELOPMENT_VERSION=$3
BRANCH=$4
WORKSPACE=${WORKSPACE:-'.'}

pushd ${WORKSPACE}

if [ -z "$PROJECT" ]; then
	echo "ERROR: Project not supplied"
	exit 1
fi

if [ -z "$RELEASE_VERSION" ]; then
	echo "ERROR: Release version not supplied"
	exit 1
fi

#--------------------------------------------
# GPG

function gpg_import() {
	local privateKeyPath="$1"
	shift
	local keyId
	keyId=$(gpg "${@}" --batch --import "$privateKeyPath" 2>&1 | tee >(cat 1>&2) | grep 'key.*: secret key imported' | sed -E 's/.*key ([^:]+):.*/\1/')
	# output the fingerprint of the imported key
	gpg "${@}" --list-secret-keys --with-colon "$keyId" | sed -E '2!d;s/.*:([^:]+):$/\1/'
}

function gpg_delete() {
	local fingerprint="$1"
	shift
	gpg "${@}" --batch --yes --delete-secret-keys "$fingerprint"
}

#--------------------------------------------
# Cleanup on exit

function cleanup() {
  if [ -n "$IMPORTED_KEY" ]; then
    echo "Deleting imported GPG private key..."
    gpg_delete "$IMPORTED_KEY" || true
  fi
  if [ -d "$RELEASE_GPG_HOMEDIR" ]; then
    echo "Cleaning up GPG homedir..."
    rm -rf "$RELEASE_GPG_HOMEDIR" || true
    echo "Clearing GPG agent..."
    gpg-connect-agent reloadagent /bye || true
  fi
}

trap "cleanup" EXIT

#--------------------------------------------
function log() {
  echo 1>&2 "$@"
}

function uploadArtifactsToCentralAndPublishToGitHub() {
  # JReleaser-based build
  source "$SCRIPTS_DIR/jreleaser-setup.sh"

  local CONFIG_FILE="$SCRIPTS_DIR/jreleaser/configuration/jreleaser.yml"
  if [[ ${MAVEN_CENTRAL:-true} == false ]]; then
    CONFIG_FILE="$SCRIPTS_DIR/jreleaser/configuration/jreleaser_no_central.yml"
  fi

  local release_config="$SCRIPTS_DIR/jreleaser/configuration/publish.yml"
  yq '.release.github.commitAuthor.name = strenv(RELEASE_AUTHOR_NAME) |
      .release.github.commitAuthor.email = strenv(RELEASE_AUTHOR_EMAIL) |
      .release.github.changelog.hide.contributors |= (. + [strenv(RELEASE_AUTHOR_NAME)] | unique)' \
    "$CONFIG_FILE" > "$release_config"

  # We are using "staged deployments" here.
  # The idea is that we first just upload the bundle do more work and then publish it.
  # The stages are controlled by the `JRELEASER_MAVENCENTRAL_STAGE` parameter.
  #
  # See also: https://jreleaser.org/guide/latest/reference/deploy/maven/maven-central.html#_staged_deployments

  if [ -f "$SCRIPTS_DIR/jreleaser/github-release-note-template/$PROJECT.tpl" ]; then
    cp "$SCRIPTS_DIR/jreleaser/github-release-note-template/$PROJECT.tpl" "$SCRIPTS_DIR/jreleaser/changelog.tpl"
  else
    cp "$SCRIPTS_DIR/jreleaser/github-release-note-template/generic.tpl" "$SCRIPTS_DIR/jreleaser/changelog.tpl"
  fi

  # determine the main body of the release notes..
  local NOTES_CONTENT=""
  if [ -n "$NOTES_FILE" -a -f "$NOTES_FILE" ]; then
    # a notes file was passed to the script - read its contents as the main content
    NOTES_CONTENT=$(cat "$NOTES_FILE")
  else
    # use the generic content
    NOTES_CONTENT="This release introduces a few minor improvements as well as bug fixes."
  fi

  # Determine the previous release tag so that JReleaser generates the changelog
  #  only for the commits between the two tags (instead of all commits from HEAD).
  local PREVIOUS_TAG_NAME=""
  if [ -n "$TAG_NAME" ]; then
    PREVIOUS_TAG_NAME=$(git tag --merged HEAD \
      | grep -E '^[0-9]+\.[0-9]+\.[0-9]+(\.[A-Za-z][A-Za-z0-9]*)*$' \
      | sort -V \
      | awk -v v="$TAG_NAME" '$0 < v' \
      | tail -n 1)
  fi
  if [ -z "$PREVIOUS_TAG_NAME" ]; then
    log "WARNING: could not determine the previous release tag for $TAG_NAME; the changelog might include all commits from HEAD."
  else
    log "Previous release tag determined as: $PREVIOUS_TAG_NAME"
  fi

  # we print the template into a "known" location" so that the
  # other "main" template can reference it and so that we could use properties in the release notes as well:
  #
  # but if the main template does not use the partial, we still pass the content of the notes through -P to JReleaser.
  echo "$NOTES_CONTENT" > "$SCRIPTS_DIR/jreleaser/notesContent.tpl"

  JRELEASER_MAVENCENTRAL_STAGE="UPLOAD" "$SCRIPTS_DIR/jreleaser/bin/jreleaser" full-release \
      -Djreleaser.project.version="$RELEASE_VERSION" \
      "-Djreleaser.project.java.group.id=${RELEASE_GROUP_ID:?Missing project group ID}" \
      --config-file "$release_config" \
      --basedir "$(realpath "$WORKSPACE")" \
      -PreleaseVersionFamily="$RELEASE_VERSION_FAMILY" -PreleaseVersion="$RELEASE_VERSION"  \
      -PnotesContent="$NOTES_CONTENT" -PtagName="$TAG_NAME" -PpreviousTagName="$PREVIOUS_TAG_NAME"

}

function currentDeploymentId() {
  local JRELEASER_LOG_FILE="$(realpath $WORKSPACE)/out/jreleaser/trace.log"
  local DEPLOYMENT_ID=$(grep 'Bundle .* uploaded as deployment ' "$JRELEASER_LOG_FILE" | awk '{print $NF}')
  log "Found the deployment id: $DEPLOYMENT_ID"
  echo "$DEPLOYMENT_ID"
}

#--------------------------------------------

#--------------------------------------------
# Actual script

if [ -z "$DEVELOPMENT_VERSION" ]; then
	echo "ERROR: Development version not supplied"
	exit 1
fi

#--------------------------------------------
# Environment variables

if [ -z "$RELEASE_GPG_PRIVATE_KEY_PATH" ]; then
  echo "ERROR: environment variable RELEASE_GPG_PRIVATE_KEY_PATH is not set"
  exit 1
fi

# keep the RELEASE_GPG_HOMEDIR just for the sake of the old release jobs,
# if those relied on this env variable:
export RELEASE_GPG_HOMEDIR="$SCRIPTS_DIR/.gpg"
#we probably can remove the following env variable once all releases are using JReleaser:
export GNUPGHOME="$RELEASE_GPG_HOMEDIR"
# this env variable is used by JReleaser to find the keys to sing things:
export JRELEASER_GPG_HOMEDIR="$RELEASE_GPG_HOMEDIR"

mkdir -p -m 700 "$RELEASE_GPG_HOMEDIR"
IMPORTED_KEY="$(gpg_import "$RELEASE_GPG_PRIVATE_KEY_PATH")"
if [ -z "$IMPORTED_KEY" ]; then
	echo "Failed to import GPG key"
	exit 1
fi

source "$SCRIPTS_DIR/utils.sh"
configure_release_author

RELEASE_VERSION_FAMILY=$(echo "$RELEASE_VERSION" | sed -E 's/^([0-9]+\.[0-9]+).*/\1/')

TAG_NAME=$(release_tag "$RELEASE_VERSION")

# JReleaser's release hook pushes after Central staging and before GitHub publication.
export RELEASE_PUSH_SCRIPT="$SCRIPTS_DIR/push-prepared-release.sh"
# JReleaser also executes release hooks during dry runs. Pass the script flag through.
export RELEASE_PUSH_DRY_RUN="$DRY_RUN"
export RELEASE_PUSH_BRANCH="$BRANCH"
export RELEASE_PUSH_TAG="$TAG_NAME"
export RELEASE_BASE_SHA=${RELEASE_BASE_SHA:?Missing selected project commit}

uploadArtifactsToCentralAndPublishToGitHub
if [[ ${MAVEN_CENTRAL:-true} == true && "$DRY_RUN" == false ]]; then
  DEPLOYMENT_ID=$(currentDeploymentId)
  if ! [[ "$DEPLOYMENT_ID" =~ ^[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}$ ]]; then
    echo "ERROR: Expected one Maven Central deployment ID, got [$DEPLOYMENT_ID]" >&2
    exit 1
  fi
  printf '%s\n' "$DEPLOYMENT_ID" > "$DEPLOYMENT_ID_FILE"
fi

popd
