---
title: Shop microservices, from commit to production
subtitle: CI/CD with Jenkins and Docker, final project
author: Ahmed Seddik Bouchiba, Firas Ben Said, Issam Rouached
lang: en
---

## The project

An online shop made of five NestJS services, a gateway and a dashboard. When a customer orders, the order service asks the stock service (gRPC) and tells the notification service (Kafka). A broken version would lose orders or sell products that are not in stock, so each change is built, tested and checked in staging before production.

Repository: <https://github.com/Bouchiba43/shop-microservices-cicd>. The project started from our own `tp-services-api` exercise.

## The pipeline

**TODO (Firas):** screenshot of the pipeline, then what each stage does and why.

### Decisions about the platform

- **Everything is a file.** `make setup` starts Jenkins, its agents, Prometheus and Grafana. Users, credentials, agents and jobs come from `jenkins/jenkins.yaml`. A new computer gets the same Jenkins without a click.
- **Compile once.** The images copy the compiled files that passed the tests. They do not compile again.
- **Two agents, two jobs.** `linux-agent` compiles and tests. Only `docker-agent` can control Docker and receives the Docker Hub token.
- **Integration tests before the push.** `ci/integration.sh` starts the real images with PostgreSQL and Kafka on a private network, places an order, checks the stock and the notification, then removes everything.

## Monitoring

Prometheus reads Jenkins every 15 seconds, and also the services of staging and production. Grafana has two dashboards:

- **Jenkins:** builds by result, build duration, queue, executors, and the duration of each stage.
- **Shop:** requests, errors, response time and orders of each environment.

**DORA metric.** The panel *Builds by result* is close to the **change failure rate**, the share of deployments that fail. If the red part grows, our changes are too large or our tests miss something. The real metric only counts production, so it would need the results of the production stage alone.

## Bonus features

| Bonus | Problem it solves |
|:--|:------|
| Security scan | An image can contain a known flaw even if our code is correct. Trivy scans each image, and a critical flaw that has a fix stops the pipeline before the push. |
| App + database | Tests with fakes do not show an SQL or a Kafka error. These tests use the real images, PostgreSQL and Kafka. |
| App metrics | A service can answer and still fail often. The panels show requests and errors in staging and production. |
| Health check | A container that runs is not always ready. Docker and the gateway check each service. |
| Code coverage | Shows the code that no test runs. The build turns yellow under 70% of the lines. |
| Code quality | ESLint finds mistakes that compile. A warning stops the stage. |
| GitHub Actions | Each push is checked, even when our computers are off. |
| Multibranch | A problem is found in the pull request, before the merge. |
| Slack | The team sees the result without opening Jenkins. |
| Windows agent | Proves that the code also works on Windows. Terraform creates the machine. |
| Kubernetes | Updates without interruption, and goes back alone if the new version is not healthy. |
| Pod agents | Each build starts on a clean machine, deleted at the end. |
| Rollback job | **TODO (Firas)** |
| Automatic trigger | Jenkins polls Git every two minutes and starts a build when it detects a new commit. Builds of the same job run one at a time. |
| Timeouts, retries | The pipeline stops after 30 minutes. Each Docker image push can be attempted up to three times to recover from brief failures. |

### GitHub Actions compared with Jenkins

Both run the same checks here: installation, ESLint, compilation, unit and HTTP tests of the five services and the dashboard.

| | GitHub Actions | Our Jenkins |
|:--|:----|:----|
| Setup | One file of about 75 lines | A server, two agents and their configuration |
| Speed of the same checks | 42 to 67 s (4 runs) | 44 and 49 s (2 runs) |
| Parallel work | One machine per service | Three executors on one computer |
| Cost | Free for a public repository | Free, but uses our computer and must stay on |
| Control | GitHub chooses the machines | We choose the tools, the network and the machines |
| Deployment | Cannot reach our computer without installing a runner on it | Deploys to them directly |

We keep both. GitHub Actions gives a fast answer on each push. Jenkins does what needs our computer: images, staging, approval and production.

## Problems met and solutions

**1. An agent could take the place of another one.** Both agents read their secret from the same volume. During a review we connected to Jenkins from `linux-agent` with the secret of `docker-agent`, which receives the Docker Hub token. Each agent now has its own volume.

**2. Jenkins kept an old token.** After a new token in the settings, `make setup` changed nothing: Docker Compose does not see that the value of a secret is different. The script now gives Compose a checksum of the settings, so Jenkins restarts when they change.

**3. The coverage was wrong.** Jenkins showed 73.98%, but the reports of the services gave 70.30%. Several services have a file with the same path, `src/metrics.ts`, and Jenkins counted them as one. The reports now use paths from the root of the repository.

**TODO (Firas):** replace one of these with a problem you met, if you prefer. The lab asks for three.

## Who did what

| | Main work |
|:--|:------|
| Ahmed Seddik Bouchiba | Corrections of the application, images, Jenkins configuration, monitoring, security scan, integration tests, coverage, Kubernetes, Windows agent |
| Firas Ben Said | HTTP tests of orders and GraphQL, agents, **TODO: pipeline and deployments** |
| Issam Rouached | Dependency checks, catalogue unit and HTTP tests, dashboard release badge, Jenkins polling, timeout and retries, README updates |
