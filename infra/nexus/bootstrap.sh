#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."

base=http://127.0.0.1:8081
api=$base/service/rest/v1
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
source .local/nexus-publisher.env
admin_password=$(cat .local/nexus-admin.password)

echo 'Waiting for Nexus to accept writes.'
for ((attempt = 1; attempt <= 120; attempt++)); do
    if curl -fsS --max-time 3 "$api/status/writable" >/dev/null 2>&1; then
        break
    fi
    if ((attempt == 120)); then
        echo 'Nexus did not become ready. See docker compose logs nexus.' >&2
        exit 1
    fi
    sleep 3
done

admin() {
    curl --silent --show-error --fail-with-body --max-time 30 -u "admin:$admin_password" "$@"
}

out_of_step() {
    echo "$1 The Nexus volume and .local/ are out of step." >&2
    echo 'Restore the .local/ files that belong to this volume, or run make reset to delete all lab data and start over.' >&2
    exit 1
}

status=$(curl --silent --output /dev/null --write-out '%{http_code}' --max-time 30 \
    -u "admin:$admin_password" "$api/security/realms/active")
case "$status" in
    200) ;;
    401)
        # First run: replace the generated first-run password with the one in .local/.
        new_password=$admin_password
        admin_password=$(docker compose exec -T nexus cat /nexus-data/admin.password 2>/dev/null) ||
            out_of_step 'Nexus rejects .local/nexus-admin.password and its first-run password is gone.'
        printf '%s' "$new_password" |
            admin -X PUT -H 'Content-Type: text/plain' --data-binary @- "$api/security/users/admin/change-password"
        admin_password=$new_password
        ;;
    *)
        echo "Nexus returned HTTP $status for an admin request. See docker compose logs nexus." >&2
        exit 1
        ;;
esac

put_json() {
    admin -X PUT -H 'Content-Type: application/json' --data-binary @- "$api/$1"
}

post_json() {
    admin -X POST -H 'Content-Type: application/json' --data-binary @- "$api/$1"
}

admin "$api/security/anonymous" | jq '.enabled = false' | put_json security/anonymous
admin "$api/security/realms/active" | jq '. + if index("DockerToken") then [] else ["DockerToken"] end' |
    put_json security/realms/active

repositories=$(admin "$api/repositories")
if ! jq -e 'any(.[]; .name == "docker-hosted")' <<<"$repositories" >/dev/null; then
    post_json repositories/docker/hosted <<'JSON'
{
  "name": "docker-hosted",
  "online": true,
  "storage": {"blobStoreName": "default", "strictContentTypeValidation": true, "writePolicy": "ALLOW_ONCE"},
  "docker": {"v1Enabled": false, "forceBasicAuth": true, "httpPort": 5000}
}
JSON
fi

if ! admin "$api/security/roles/publisher" >/dev/null 2>&1; then
    post_json security/roles <<'JSON'
{
  "id": "publisher",
  "name": "Artifact publisher",
  "description": "Resolve Maven dependencies and publish Maven and Docker artifacts",
  "privileges": [
    "nx-repository-view-maven2-maven-public-browse",
    "nx-repository-view-maven2-maven-public-read",
    "nx-repository-view-maven2-maven-releases-browse",
    "nx-repository-view-maven2-maven-releases-read",
    "nx-repository-view-maven2-maven-releases-add",
    "nx-repository-view-maven2-maven-releases-edit",
    "nx-repository-view-maven2-maven-snapshots-browse",
    "nx-repository-view-maven2-maven-snapshots-read",
    "nx-repository-view-maven2-maven-snapshots-add",
    "nx-repository-view-maven2-maven-snapshots-edit",
    "nx-repository-view-docker-docker-hosted-browse",
    "nx-repository-view-docker-docker-hosted-read",
    "nx-repository-view-docker-docker-hosted-add",
    "nx-repository-view-docker-docker-hosted-edit"
  ],
  "roles": []
}
JSON
fi

users=$(admin "$api/security/users?userId=$NEXUS_USER")
if ! jq -e --arg user "$NEXUS_USER" 'any(.[]; .userId == $user and .source == "default")' <<<"$users" >/dev/null; then
    jq -n --arg user "$NEXUS_USER" --arg password "$NEXUS_PASSWORD" '{
      userId: $user, firstName: "Artifact", lastName: "Publisher",
      emailAddress: "publisher@example.invalid", password: $password,
      status: "active", roles: ["publisher"]
    }' | post_json security/users
else
    # Keep the existing account in step with .local/nexus-publisher.env.
    printf '%s' "$NEXUS_PASSWORD" |
        admin -X PUT -H 'Content-Type: text/plain' --data-binary @- "$api/security/users/$NEXUS_USER/change-password"
fi

curl --silent --show-error --fail --max-time 15 -u "$NEXUS_USER:$NEXUS_PASSWORD" \
    "$api/status/check" -o /dev/null || {
    # A scoped account can read the Maven group without administrative status permissions.
    curl --silent --show-error --fail --max-time 30 -u "$NEXUS_USER:$NEXUS_PASSWORD" \
        "$base/repository/maven-public/" -o /dev/null
} || out_of_step 'Nexus rejects the publisher credentials in .local/nexus-publisher.env.'
echo 'Nexus is ready. Publisher credentials are in .local/nexus-publisher.env.'
