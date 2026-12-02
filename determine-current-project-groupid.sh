#!/usr/bin/env -S bash -e

PROJECT=${1:?Missing project}
WORKSPACE=${WORKSPACE:-.}

case "$PROJECT" in
  infra-extensions|infra-theme) echo org.hibernate.infra ;;
  infra-develocity) echo org.hibernate.infra.develocity ;;
  hcann) echo org.hibernate.common ;;
  localcache) echo org.hibernate.local-cache ;;
  orm)
    if [[ $(git -C "$WORKSPACE" symbolic-ref -q --short HEAD) == 5.* ]]; then
      echo org.hibernate
    else
      echo org.hibernate.orm
    fi
    ;;
  reactive) echo org.hibernate.reactive ;;
  models) echo org.hibernate.models ;;
  accessor) echo org.hibernate.accessor ;;
  nosql) echo org.hibernate.nosql ;;
  infra-gradle-plugin) echo org.hibernate.build.gradle ;;
  migration-recipes) echo org.hibernate.migration ;;
  *)
    if [[ -f "$WORKSPACE/gradlew" ]]; then
      echo "ERROR: An unsupported Gradle project: $PROJECT" >&2
      exit 1
    fi
    mvn -f "$WORKSPACE/pom.xml" org.apache.maven.plugins:maven-help-plugin:evaluate -Dexpression=project.groupId -q -DforceStdout
    ;;
esac
