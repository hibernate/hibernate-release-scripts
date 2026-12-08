#!/usr/bin/env -S bash -e

DEPLOYMENT_ID=${1:?Missing Maven Central deployment ID}
RELEASE_VERSION=${2:?Missing release version}
WORKSPACE=${WORKSPACE:-.}
SCRIPTS_DIR=$(dirname -- "$(realpath "${BASH_SOURCE[0]}")")

source "$SCRIPTS_DIR/jreleaser-setup.sh"

JRELEASER_MAVENCENTRAL_STAGE=PUBLISH JRELEASER_DEPLOY_MAVEN_MAVENCENTRAL_DEPLOYMENT_ID="$DEPLOYMENT_ID" \
  JRELEASER_SKIP_RELEASE=true "$SCRIPTS_DIR/jreleaser/bin/jreleaser" deploy \
  -Djreleaser.project.version="$RELEASE_VERSION" \
  "-Djreleaser.project.java.group.id=${RELEASE_GROUP_ID:?Missing project group ID}" \
  --config-file "$SCRIPTS_DIR/jreleaser/configuration/jreleaser.yml" \
  --basedir "$(realpath "$WORKSPACE")"
