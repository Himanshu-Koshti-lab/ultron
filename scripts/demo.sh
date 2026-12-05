#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

set -a
source .local/nexus-publisher.env
set +a
export NEXUS_URL=http://127.0.0.1:8081 REGISTRY=127.0.0.1:5000
export MAVEN_IN_DOCKER=1

for stage in jar image verify; do
    bash scripts/deliver.sh "$stage"
done
