#!/usr/bin/env bash
# Capture the webhook payload locally, including the Jira-specific version suffix.
set -euo pipefail
script=$(realpath "$(dirname "$0")/../jira-release.sh")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat >"$work/curl" <<'MOCK'
#!/usr/bin/env bash
while (( $# )); do
  if [[ $1 == -d ]]; then echo "$2"; exit; fi
  shift
done
exit 1
MOCK
chmod +x "$work/curl"
export PATH="$work:$PATH" JIRA_WEBHOOK_SECRET=fixture
"$script" hcann 7.0.4.Final 7.0.5-SNAPSHOT | jq -e '
  .data == {projectKey:"HCANN",releaseVersion:"7.0.4.Final",nextVersion:"7.0.5.Final"}
' >/dev/null
