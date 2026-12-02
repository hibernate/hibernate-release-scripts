#!/usr/bin/env -S bash -e

DEPLOYMENT_ID=${1:?Missing Maven Central deployment ID}
PROJECT=${2:?Missing project}
RELEASE_VERSION=${3:?Missing release version}
WORKSPACE=${WORKSPACE:-.}
SCRIPTS_DIR=$(dirname -- "$(realpath "${BASH_SOURCE[0]}")")

source "$SCRIPTS_DIR/utils.sh"
source "$SCRIPTS_DIR/jreleaser-setup.sh"

JRELEASER_MAVENCENTRAL_STAGE=PUBLISH JRELEASER_DEPLOY_MAVEN_MAVENCENTRAL_DEPLOYMENT_ID="$DEPLOYMENT_ID" \
  JRELEASER_SKIP_RELEASE=true "$SCRIPTS_DIR/jreleaser/bin/jreleaser" deploy \
  -Djreleaser.project.version="$RELEASE_VERSION" \
  "-Djreleaser.project.java.group.id=${RELEASE_GROUP_ID:?Missing project group ID}" \
  --config-file "$(release_jreleaser_config "$PROJECT")" \
  --basedir "$(realpath "$WORKSPACE")"
