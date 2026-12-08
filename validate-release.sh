#!/usr/bin/env -S bash -e

source "$(dirname "$(realpath "$0")")/utils.sh"

PROJECT=$1
RELEASE_VERSION=$2
WORKSPACE=${WORKSPACE:-'.'}
if [ -f "$WORKSPACE/changelog.md" ]; then
  CHANGELOG=$WORKSPACE/changelog.md
else
  CHANGELOG=$WORKSPACE/changelog.txt
fi
README=$WORKSPACE/README.md

pushd ${WORKSPACE}

if [ -z "$PROJECT" ]; then
	echo "ERROR: Project not supplied"
	exit 1
fi
if [ -z "$RELEASE_VERSION" ]; then
	echo "ERROR: Release version argument not supplied"
	exit 1
fi

check_release_project "$PROJECT"
TAG_NAME=$(release_tag "$RELEASE_VERSION")

echo "Looking up the tag $TAG_NAME on the remote..."
FOUND_TAGS=$(git ls-remote --tags origin "refs/tags/$TAG_NAME")
echo "Finished looking up the tag... "

if [ -n "$FOUND_TAGS" ]
then
	echo "ERROR: tag '$TAG_NAME' already exists, aborting. If you really want to release this version, delete the tag in the workspace first."
	echo "ERROR: found the following tags: $FOUND_TAGS"
	exit 1
else
	echo "SUCCESS: tag '$TAG_NAME' does not exist"
fi

# ORM does this as part of its prepare Gradle task
if [ "$PROJECT" != "orm" ] && [ "$PROJECT" != "nosql" ] && [ "$PROJECT" != "reactive" ]; then
	# Only check README updates if it's actually possible that it contains things to update
	if grep -Eq "^\*?Version: .*\*?$|<version>" $README
	then
		if grep -q "$RELEASE_VERSION" $README
		then
			echo "SUCCESS: $README looks updated"
		else
			echo "ERROR: $README has not been updated"
			exit 1
		fi
	fi

	# Only check the changelog updates if the changelog file actually exists:
	if [ -f $CHANGELOG ]; then
		if grep -q "$RELEASE_VERSION" $CHANGELOG ;
		then
			echo "SUCCESS: $CHANGELOG looks updated"
		else
			echo "ERROR: $CHANGELOG has not been updated"
			exit 1
		fi
	fi
fi

popd
