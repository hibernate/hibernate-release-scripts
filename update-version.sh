#!/usr/bin/env -S bash -e

MESSAGE=""

while getopts 'm:' opt; do
  case "$opt" in
  m)
    MESSAGE="$OPTARG"
    ;;
  \?)
    usage
    exit 1
    ;;
  esac
done

shift $((OPTIND - 1))

SCRIPTS_DIR="$(readlink -f ${BASH_SOURCE[0]} | xargs dirname)"

PROJECT=$1
NEW_VERSION=$2
# If set, Project version is inherited from parent (maven requires a different command)
VERSION_INHERITED=$3
WORKSPACE=${WORKSPACE:-'.'}

if [ -z "$PROJECT" ]; then
	echo "ERROR: Project not supplied"
	exit 1
fi
if [ -z "$MESSAGE" ]; then
	echo "ERROR: Commit message was not supplied"
	exit 1
fi
if [ -z "$NEW_VERSION" ]; then
	echo "ERROR: New version argument not supplied"
	exit 1
fi

echo "Setting version to '$NEW_VERSION'";

pushd "$WORKSPACE"
source "$SCRIPTS_DIR/utils.sh"
version_file=$(project_version_file HEAD)

# Published examples keep the release version when the project advances to its next snapshot.
if [[ "$NEW_VERSION" != *-SNAPSHOT ]]; then
  # Older Tools branches have only some of these examples.
  if [ "$PROJECT" == tools ]; then
    for file in ant/docs/5-minute-tutorial.md ant/docs/reference-guide.md \
        gradle/docs/5-minute-tutorial.md gradle/docs/examples/5-minute-tutorial/app/build.gradle; do
      [ -f "$file" ] || continue
      case "$file" in
        ant/docs/*)
          version=$NEW_VERSION
          if [ "$file" == ant/docs/5-minute-tutorial.md ]; then
            version="the-hibernate-tools-version-to-use, e.g. $version"
          fi
          sed -Ei "s/(hibernate[.-]tools\.version\" value=\")[^\"]*/\1$version/" "$file"
          ;;
        gradle/docs/*)
          sed -Ei "s/(id 'org\.hibernate\.tool\.hibernate-tools-gradle' version ')[^']*/\1$NEW_VERSION/" "$file"
          ;;
      esac
    done
  fi

  # Older Reactive branches have templates but lack the task that updates them.
  if [ "$PROJECT" == reactive ] && [ -d tooling/jbang ]; then
    gradle_tasks=$(./gradlew tasks --all --console=plain --no-scan --no-daemon --no-build-cache)
    if grep -qE '^release:updateJBangTemplates([[:space:]]|$)' <<< "$gradle_tasks"; then
      ./gradlew :release:updateJBangTemplates "-PreleaseVersion=$NEW_VERSION" --no-scan --no-daemon --no-build-cache
    fi
  fi
fi

case "$version_file" in
  gradle/version.properties)
    sed -Ei "s/^(projectVersion|hibernateVersion)=.*/\1=$NEW_VERSION/" "$version_file"
    ;;
  version.txt) printf '%s\n' "$NEW_VERSION" > "$version_file" ;;
  gradle.properties) sed -i "s/^version=.*/version=$NEW_VERSION/" "$version_file" ;;
  pom.xml)
	# Maven-based build
	source "$SCRIPTS_DIR/mvn-setup.sh"

	if [ -f bom/pom.xml ] && [ "$PROJECT" == "ogm" ]; then
		run_maven -Prelocation versions:set -DnewVersion=$NEW_VERSION -DgenerateBackupPoms=false -f bom/pom.xml
	elif [ -z "$VERSION_INHERITED" ]; then
		run_maven -Prelocation versions:set -DnewVersion=$NEW_VERSION -DgenerateBackupPoms=false
	else
			# Version inherited from parent
			run_maven -Prelocation versions:update-parent -DparentVersion="[1.0, $NEW_VERSION]" -DgenerateBackupPoms=false -DallowSnapshots=true
			run_maven -Prelocation -N versions:update-child-modules -DgenerateBackupPoms=false
	fi
    ;;
esac

git commit -a -m "$MESSAGE"

popd
