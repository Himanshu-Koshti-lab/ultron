#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

: "${NEXUS_URL:?Set the Nexus HTTP URL}"
: "${REGISTRY:?Set the Docker registry host and port}"
: "${NEXUS_USER:?Set the Nexus publisher username}"
: "${NEXUS_PASSWORD:?Set the Nexus publisher password}"
export NEXUS_URL NEXUS_USER NEXUS_PASSWORD

app=apps/sample-service
jar="$app/target/sample-service.jar"
version=$(python3 - "$app/pom.xml" <<'PY'
import sys
import xml.etree.ElementTree as ET

print(ET.parse(sys.argv[1]).getroot().findtext("{*}version"))
PY
)
image_repo="$REGISTRY/sample-service"
jar_repo=maven-releases
if [[ $version == *-SNAPSHOT ]]; then
    jar_repo=maven-snapshots
fi
artifact_url="$NEXUS_URL/repository/$jar_repo/lab/delivery/sample-service/$version"

nexus_get() {
    curl --silent --show-error --fail --max-time 120 -u "$NEXUS_USER:$NEXUS_PASSWORD" "$@"
}

maven_deploy() {
    local args=(-B -ntp -s config/maven/settings.xml -f "$app/pom.xml" clean deploy)
    if [[ ${MAVEN_IN_DOCKER:-0} != 1 ]]; then
        mvn "${args[@]}"
        return
    fi

    mkdir -p .local/m2
    docker run --rm --network local-delivery-lab_default \
        --user "$(id -u):$(id -g)" \
        -e NEXUS_URL=http://nexus:8081 -e NEXUS_USER -e NEXUS_PASSWORD \
        -v "$PWD:/workspace" -w /workspace \
        maven:3.9.11-eclipse-temurin-21 mvn -Dmaven.repo.local=/workspace/.local/m2 "${args[@]}"
}

login() {
    export DOCKER_CONFIG
    DOCKER_CONFIG=$(mktemp -d)
    trap 'rm -rf "$DOCKER_CONFIG"' EXIT
    printf '%s' "$NEXUS_PASSWORD" | docker login "$REGISTRY" -u "$NEXUS_USER" --password-stdin
}

case "${1:-}" in
    jar)
        maven_deploy
        published_version=$version
        if [[ $jar_repo == maven-snapshots ]]; then
            published_version=$(nexus_get "$artifact_url/maven-metadata.xml" |
                python3 -c '
import sys
import xml.etree.ElementTree as ET

metadata = ET.parse(sys.stdin)
for entry in metadata.findall("./versioning/snapshotVersions/snapshotVersion"):
    if entry.findtext("extension") == "jar" and not entry.findtext("classifier"):
        print(entry.findtext("value"))
        break
else:
    sys.exit("No published JAR in snapshot metadata")
')
        fi
        printf '%s\n' "$artifact_url/sample-service-$published_version.jar" > "$app/target/published-jar"
        ;;
    image)
        login
        tag=$version
        if [[ $jar_repo == maven-snapshots ]]; then
            tag="${version}-$(date -u +%Y%m%d%H%M%S)-$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')"
        fi
        docker build --pull -t "$image_repo:$tag" "$app"
        docker push "$image_repo:$tag" | tee "$app/target/docker-push.log"
        digest=$(awk '/digest: sha256:/ {for (i=1; i<NF; i++) if ($i=="digest:") print $(i+1)}' "$app/target/docker-push.log")
        [[ $digest =~ ^sha256:[a-f0-9]{64}$ ]]
        printf '%s@%s\n' "$image_repo" "$digest" > "$app/target/published-image"
        ;;
    verify)
        nexus_get "$(cat "$app/target/published-jar")" -o "$app/target/downloaded.jar"
        cmp "$jar" "$app/target/downloaded.jar"
        login
        published_image=$(cat "$app/target/published-image")
        docker pull "$published_image"
        container=$(docker run -d "$published_image")
        trap 'docker rm -f "$container" >/dev/null; rm -rf "$DOCKER_CONFIG"' EXIT
        docker cp "$container:/app/app.jar" "$app/target/image.jar"
        cmp "$jar" "$app/target/image.jar"
        for ((attempt = 1; attempt <= 45; attempt++)); do
            status=$(docker inspect --format '{{.State.Status}} {{.State.Health.Status}}' "$container")
            case "$status" in
                'running healthy')
                    printf 'Verified %s and %s\n' "$(cat "$app/target/published-jar")" "$published_image"
                    exit 0
                    ;;
                'running starting') sleep 2 ;;
                *) break ;;
            esac
        done
        docker logs "$container"
        echo "Smoke test failed ($status)." >&2
        exit 1
        ;;
    *)
        echo 'Usage: bash scripts/deliver.sh {jar|image|verify}' >&2
        exit 2
        ;;
esac
