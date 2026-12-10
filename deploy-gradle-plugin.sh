#!/usr/bin/env -S bash -e

SCRIPTS_DIR="$(readlink -f ${BASH_SOURCE[0]} | xargs dirname)"

PROJECT=$1
WORKSPACE=${WORKSPACE:-'.'}

pushd ${WORKSPACE}

if [ -z "$PROJECT" ]; then
	echo "ERROR: Project not supplied"
	exit 1
fi

if [ "$PROJECT" == "orm" ] || [ "$PROJECT" == "infra-gradle-plugin" ]; then
  ./gradlew releaseGradlePluginPerform
fi

if [ "$PROJECT" == "tools" ]; then
  source "$SCRIPTS_DIR/utils.sh"
  run_maven deploy -DpublishPlugin=true -DperformRelease=true \
        -Pdocbook,documentation-pdf,dist,perf,relocation,release \
    		-DskipTests=true -DskipITs -Dcheckstyle.skip=true
fi

popd
