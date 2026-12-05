SHELL := /bin/bash
export DOCKER_GID := $(shell stat -c '%g' /var/run/docker.sock)

.PHONY: up bootstrap demo down reset prune

# .env lets plain docker compose commands find DOCKER_GID too.
up:
	printf 'DOCKER_GID=%s\n' "$$DOCKER_GID" > .env
	bash infra/credentials.sh
	docker compose up -d --build

bootstrap:
	bash infra/nexus/bootstrap.sh

demo: up
	$(MAKE) bootstrap
	bash scripts/demo.sh

down:
	docker compose down

# Deletes the Nexus and Jenkins volumes and the credentials that belong to them.
reset:
	@read -r -p 'Delete all Nexus and Jenkins data and .local/? [y/N] ' answer && [[ $$answer == [yY] ]]
	docker compose down -v
	rm -rf .local

prune:
	bash scripts/prune-snapshots.sh
