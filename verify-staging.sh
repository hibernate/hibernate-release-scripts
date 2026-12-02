#!/usr/bin/env -S bash -e

STAGING_DIRECTORY=$(realpath -e "${1:?Missing staging directory}")
PROJECT=${2:?Missing project}
VERSION=${3:?Missing version}

function fail() {
  echo "ERROR: $*" >&2
  exit 1
}

if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(([.-][[:alnum:]_]+)*-SNAPSHOT|\.(Final|(Alpha|Beta|CR)[0-9]+))?$ ]]; then
  fail "Unexpected Maven version: $VERSION"
fi
cd "$STAGING_DIRECTORY"
if [ -n "$(find . -type l -print -quit)" ]; then
  fail "Symbolic link in Maven staging directory"
fi

# Nexus2 needs snapshot metadata to resolve timestamped artifacts. Release
# bundles leave metadata generation to Maven Central.
metadata_pattern='.*/maven-metadata\.xml(\.(md5|sha1|sha256|sha512))?'
if [[ "$VERSION" != *-SNAPSHOT ]]; then
  find . -regextype posix-extended -type f -regex "$metadata_pattern" -delete
fi
mapfile -d '' -t POMS < <(find . -name '*.pom' -type f -print0)
if [ "${#POMS[@]}" -eq 0 ]; then
  fail "No Maven publications staged for $PROJECT $VERSION"
fi
shopt -s nullglob dotglob
VERIFIED=0
for POM in "${POMS[@]}"; do
  DIR=${POM%/*}
  ARTIFACT_PATH=${DIR%/*}
  ARTIFACT=${ARTIFACT_PATH##*/}
  GROUP_PATH=${ARTIFACT_PATH%/*}
  GROUP_PATH=${GROUP_PATH#./}
  if [[ "${DIR##*/}" != "$VERSION" || ! "$GROUP_PATH" =~ ^[[:alnum:]_-]+(/[[:alnum:]_-]+)*$ ||
        ! "$ARTIFACT" =~ ^[[:alnum:]_.-]+$ ]]; then
    fail "Unexpected coordinates for $VERSION in $POM"
  fi
  PREFIX=${POM%.pom}
  EXPECTED_NAME="$ARTIFACT-$VERSION"
  if [[ "${PREFIX##*/}" != "$EXPECTED_NAME" ]]; then
    # Maven file repositories replace SNAPSHOT with a timestamp and build number.
    TIMESTAMPED_NAME="$DIR/$ARTIFACT-${VERSION%-SNAPSHOT}-"
    if [[ "$VERSION" != *-SNAPSHOT || "$PREFIX" != "$TIMESTAMPED_NAME"* ]] ||
        ! [[ "${PREFIX#"$TIMESTAMPED_NAME"}" =~ ^[0-9]{8}\.[0-9]{6}-[0-9]+$ ]]; then
      fail "Unexpected POM filename: $POM"
    fi
  fi

  for FILE in "$DIR"/*; do
    if [[ "$VERSION" == *-SNAPSHOT && -f "$FILE" && "$FILE" =~ $metadata_pattern ]]; then
      continue
    fi
    SUFFIX=${FILE#"$PREFIX"}
    if [[ ! -f "$FILE" || "$FILE" == "$SUFFIX" || ! "$SUFFIX" =~ ^(-[[:alnum:]_.-]+)?\.[[:alnum:]_.-]+$ ]]; then
      fail "Unexpected file alongside $POM: $FILE"
    fi
    VERIFIED=$((VERIFIED + 1))
  done
done
if [ "$VERIFIED" -ne "$(find . -regextype posix-extended -type f ! -regex "$metadata_pattern" -printf . | wc -c)" ]; then
  fail "Every staged file must belong to exactly one Maven publication"
fi
