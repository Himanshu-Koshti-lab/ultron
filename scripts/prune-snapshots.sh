#!/usr/bin/env bash
# Delete all but the newest KEEP snapshot images of sample-service from docker-hosted.
set -euo pipefail
cd "$(dirname "$0")/.."

keep=${KEEP:-5}
api=http://127.0.0.1:8081/service/rest/v1
admin_password=$(cat .local/nexus-admin.password)

admin() {
    curl --silent --show-error --fail-with-body --max-time 30 -u "admin:$admin_password" "$@"
}

components='[]'
token=''
while :; do
    page=$(admin --get "$api/search" --data-urlencode repository=docker-hosted \
        --data-urlencode name=sample-service ${token:+--data-urlencode "continuationToken=$token"})
    components=$(jq -c --argjson page "$page" '. + $page.items' <<<"$components")
    token=$(jq -r '.continuationToken // empty' <<<"$page")
    [[ -n $token ]] || break
done

# Snapshot tags are Maven snapshot versions (1.2.3-20261205.091700-4), so they sort by base
# version, then build time. Release tags are never touched.
mapfile -t stale < <(jq -r --argjson keep "$keep" '
    [.[] | select(.version | test("-[0-9]{8}\\.[0-9]{6}-[0-9]+$"))]
    | sort_by(.version | capture("-(?<ts>[0-9]{8}\\.[0-9]{6})-(?<n>[0-9]+)$") | [.ts, (.n | tonumber)])
    | .[0:(if length > $keep then length - $keep else 0 end)][]
    | "\(.id) \(.version)"' <<<"$components")

for entry in "${stale[@]}"; do
    admin -X DELETE "$api/components/${entry%% *}"
    echo "Deleted sample-service:${entry#* }"
done
echo "Pruned ${#stale[@]} snapshot images; kept up to $keep."
echo 'Nexus frees the disk space when its Docker cleanup and blob store compact tasks run.'
