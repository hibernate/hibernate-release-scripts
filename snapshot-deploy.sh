#!/usr/bin/env -S bash -e

SCRIPTS_DIR="$(readlink -f ${BASH_SOURCE[0]} | xargs dirname)"

PROJECT="$1"
VERSION="$2"

if [ -z "$PROJECT" ]; then
	echo "ERROR: Project not supplied"
	exit 1
fi

if [ -z "$VERSION" ]; then
	echo "ERROR: Version not supplied"
	exit 1
fi

if ! [[ $VERSION =~ ^.+-SNAPSHOT$ ]]; then
	echo "ERROR: Supplied Version (${VERSION}) is not a SNAPSHOT"
	exit 1
fi

: "${SNAPSHOT_STAGING_DIRECTORY:?Missing snapshot staging directory}"
if [ -f ./gradlew ]; then
  MAVEN_STAGING_DIRECTORY="$SNAPSHOT_STAGING_DIRECTORY" ./gradlew --init-script "$SCRIPTS_DIR/stage-publications.gradle" clean publishAllPublicationsToLocalStagingRepository \
    -x test --no-scan --no-daemon --no-build-cache --stacktrace
elif [ -f ./mvnw ]; then
  source "$SCRIPTS_DIR/utils.sh"
  run_maven "-Dcentral.snapshots.repo.url=file://$SNAPSHOT_STAGING_DIRECTORY" \
    -Pci-build -DskipTests=true -DskipITs clean deploy
else
  echo "ERROR: No Gradle or Maven wrapper found in $PWD for $PROJECT" >&2
  exit 1
fi
