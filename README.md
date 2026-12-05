# Local delivery lab

Build a Java 21 Spring Boot service, publish its executable JAR and Docker image to Sonatype Nexus Repository, then pull both back and verify them. Run the same delivery script from your terminal or from a local Jenkins pipeline.

## Start

This project targets Linux with a local Docker Engine on `/var/run/docker.sock`, Docker Compose v2 and Buildx. The Docker client needs access to the daemon. The host also needs Bash, Make, curl, jq and Python 3. Docker pulls the Java and Maven toolchain, so the host needs neither installed. The first run needs internet access for images, Maven dependencies and Jenkins plugins.

```sh
make demo
```

The command starts the stack, configures Nexus, and runs the full workflow. The final line gives the published Maven URL and image digest. After the first run, `bash scripts/demo.sh` reruns the delivery workflow against the running stack. `make down` stops the stack and keeps the named volumes. `make up` writes the Docker socket group to `.env`, so plain `docker compose` commands work after it.

| Service | Local address |
| --- | --- |
| Jenkins | http://127.0.0.1:8080 |
| Nexus UI and Maven repositories | http://127.0.0.1:8081 |
| Nexus Docker registry | 127.0.0.1:5000 |

Nexus setup creates a scoped publisher account, enables the Docker bearer token realm, and uses the Maven repositories provisioned by a fresh Nexus instance. The administrator password is in `.local/nexus-admin.password` and the publisher credentials are in `.local/nexus-publisher.env`. Sign in to the Nexus UI to browse repositories: anonymous access is off, so signed-out pages return 404. Keep those files with their Nexus volume: rerunning `make bootstrap` resets the publisher password to match the file, but a lost administrator password can't be recovered. `make reset` asks for confirmation, then deletes both volumes and `.local/` so you can start over. Jenkins never uses the Nexus administrator account.

If the Docker daemon has a custom insecure-registry policy, it must permit the loopback registry at `127.0.0.1:5000`. Keep the stack loopback-only. Jenkins uses the host Docker socket, which grants its jobs control of that daemon. Run trusted source and jobs on this lab.

## Run CI in Jenkins

1. Run `make up` and `make bootstrap` if you haven't run `make demo`.
2. Open Jenkins and unlock it with the password from `docker compose exec -T jenkins cat /var/jenkins_home/secrets/initialAdminPassword`. Complete the setup wizard and create an administrator account. The image already includes the Pipeline and Credentials Binding plugins.
3. Jenkins loads the `nexus-publisher` credential from `.local/nexus-publisher.env` at startup, so there is nothing to add by hand. `make up` creates that file before starting Jenkins, and Jenkins receives only that file, never the Nexus administrator password.
4. Open the preconfigured **sample-service** job and select **Build Now**. Jenkins copies the local source into its workspace for each run. After editing the Jenkinsfile, run `docker compose restart jenkins` to reload the job definition.

The pipeline runs Maven tests and deploys the JAR, builds and pushes a container with that exact JAR, then downloads the JAR and pulls the image by digest. It compares both JARs byte-for-byte to the build output and waits for the container health check. The Jenkins job and terminal demo use the same sample Maven coordinates. Run them one at a time so they don't race to update the snapshot metadata.

A snapshot image is tagged with the timestamped Maven version of its JAR, such as `0.1.0-20261205.091700-3`. Every snapshot run adds an image, so run `make prune` now and then. It deletes all but the newest five snapshot images (set `KEEP` to change that) and never touches release tags. Nexus frees the disk space when its cleanup and compact blob store tasks next run.

For a release, set the application version in `apps/sample-service/pom.xml` to a new version without the `-SNAPSHOT` suffix before building. Release versions are single-use. A failed release may already have uploaded one artifact, so check Nexus before retrying with a new version.
