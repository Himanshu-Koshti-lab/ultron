SHELL := /bin/bash

.PHONY: up bootstrap demo down

up:
	DOCKER_GID=$$(stat -c '%g' /var/run/docker.sock) docker compose up -d --build

bootstrap:
	bash infra/nexus/bootstrap.sh

demo: up
	$(MAKE) bootstrap
	bash scripts/demo.sh

down:
	docker compose down
