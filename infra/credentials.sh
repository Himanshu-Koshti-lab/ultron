#!/usr/bin/env bash
# Create the lab's local credentials once. make up runs this before starting containers,
# because Jenkins reads the publisher credentials at startup.
set -euo pipefail
cd "$(dirname "$0")/.."

umask 077
mkdir -p .local

random_password() {
    od -An -N24 -tx1 /dev/urandom | tr -d ' \n'
}

if [[ ! -s .local/nexus-admin.password ]]; then
    random_password > .local/nexus-admin.password
fi
if [[ ! -s .local/nexus-publisher.env ]]; then
    printf 'NEXUS_USER=publisher\nNEXUS_PASSWORD=%s\n' "$(random_password)" > .local/nexus-publisher.env
fi
# The jenkins user in the container must read this file. .local/ itself stays private to
# you, and Jenkins never sees the administrator password.
chmod 644 .local/nexus-publisher.env
