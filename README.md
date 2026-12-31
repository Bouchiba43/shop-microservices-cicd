# shop-microservices-cicd

A NestJS microservices monorepo demonstrating REST, gRPC, Kafka, and GraphQL working together, fronted by an nginx API gateway and a real-time Vite dashboard.

## Architecture

```
Browser / Client
      │
      ▼
  nginx :8080  (API Gateway)
  ├── /api/catalog/*   → catalog-service :3001  (REST + TypeORM)
  ├── /api/orders/*    → order-service   :3002  (REST + TypeORM + Kafka producer + gRPC client)
  ├── /graphql         → query-service   :3005  (GraphQL aggregator)
  ├── /health          → OK only if every service works
  └── /version         → running version and environment

order-service ──gRPC──► stock-service :5001  (availability check & reservation)
order-service ──Kafka──► notification-service  (event consumer)

PostgreSQL :5432  (shared by catalog-service, order-service and stock-service)
Kafka      :9092  (topic: order.created)
```

## Services

| Service              | Protocol | Port | Notes |
|----------------------|----------|------|-------|
| catalog-service      | REST     | 3001 | Products CRUD. Swagger at `/api` |
| order-service        | REST     | 3002 | Orders CRUD. Swagger at `/api` |
| query-service        | GraphQL  | 3005 | Read-only aggregator. Playground at `/graphql` |
| stock-service        | gRPC     | 5001 | `StockService.CheckAndReserve`. `/health` on 3003 |
| notification-service | Kafka    | —    | Consumes `order.created`. `/health` on 3004 |
| nginx (gateway)      | HTTP     | 8080 | Reverse proxy for all REST + GraphQL |
| dashboard            | HTTP     | 5173 | Vite dev server. In the Docker image, the gateway serves it |
| PostgreSQL           | TCP      | 5432 | Shared database `tp_microservices` |
| Kafka                | TCP      | 9092 | Single-broker, auto topic creation |

## Set up the CI/CD platform

Only Docker is needed, with about 8 GB of memory. On Windows, run the commands in WSL.

```bash
make setup           # or ./setup.sh
```

It creates the settings with random passwords, asks for a Docker Hub token (press Enter to skip it), then starts Jenkins, Prometheus and Grafana:

| Address | Content |
|---|---|
| http://localhost:8090 | Jenkins, user `admin`. The password is in `jenkins/.env` |
| http://localhost:3000 | Grafana, user `admin`, password `admin` |
| http://localhost:9090 | Prometheus |

The first start downloads several images and plugins, so it can take 10 minutes or more on a slow connection. The command can be run again at any time and keeps the data.

`make setup-stop` stops everything and keeps the data. `make setup-remove` also deletes the data.

The sections below are for working on the application itself.

## Prerequisites

- Docker + Docker Compose
- Node.js 22 + npm
- pnpm (`npm install -g pnpm`)

## Quick start

```bash
# Start Docker infrastructure + build + launch all services
make up

# Follow all logs
make logs

# Stop Node services (keeps Docker running)
make stop

# Stop everything including Docker
make down
```

## Individual commands

```bash
make build       # Compile all NestJS services + dashboard
make migrate     # Create or update the database tables
make start       # Launch compiled services as background processes
make stop        # Kill background processes
make restart     # stop + start
make status      # Show which services are running
make clean       # Stop everything and remove dist/, .logs/, .pids/
make dashboard   # Run only the dashboard dev server
```

## Tests

Run these inside a service folder, after `npm ci`:

```bash
npm test           # Unit tests (src/**/*.spec.ts), report in reports/unit.xml
npm run test:e2e   # HTTP tests (test/*.e2e-spec.ts), report in reports/http.xml
npm run test:cov   # Coverage of the unit and HTTP tests together, report in coverage/
```

## Test data

### Create a product

```bash
curl -s -X POST http://localhost:3001/products \
  -H 'Content-Type: application/json' \
  -d '{"name":"Laptop","price":1200,"stock":10}' | jq
```

### List products

```bash
curl -s http://localhost:3001/products | jq
```

### Create an order (triggers gRPC stock check + Kafka event)

```bash
curl -s -X POST http://localhost:3002/orders \
  -H 'Content-Type: application/json' \
  -d '{"productId":1,"quantity":2,"customerEmail":"client@test.com"}' | jq
```

### List orders

```bash
curl -s http://localhost:3002/orders | jq
```

### Via the gateway (same requests, port 8080)

```bash
curl -s http://localhost:8080/api/catalog/products | jq
curl -s -X POST http://localhost:8080/api/orders \
  -H 'Content-Type: application/json' \
  -d '{"productId":1,"quantity":1,"customerEmail":"client@test.com"}' | jq
```

### GraphQL queries

Open the playground at `http://localhost:3005/graphql`, or use curl:

```bash
# List all products
curl -s -X POST http://localhost:3005/graphql \
  -H 'Content-Type: application/json' \
  -d '{"query":"{ products { id name price stock } }"}' | jq

# List all orders
curl -s -X POST http://localhost:3005/graphql \
  -H 'Content-Type: application/json' \
  -d '{"query":"{ orders { id productId quantity customerEmail } }"}' | jq

# Get a single order by id
curl -s -X POST http://localhost:3005/graphql \
  -H 'Content-Type: application/json' \
  -d '{"query":"{ orderById(id: \"1\") { id productId quantity customerEmail } }"}' | jq
```

## Dashboard

The dashboard at `http://localhost:5173` shows:

- **Architecture diagram** — animated SVG of all services and connections with live request flow animations
- **Service status** — health dots per service, auto-refreshed every 5 seconds
- **E2E test buttons** — run full flows and watch packets travel through the diagram in real time
- **Kafka stream** — live feed of Kafka events from `notification-service` and `order-service` logs
- **Activity log** — timestamped trace of every step in each test run

## Why REST, gRPC, Kafka, and GraphQL are not interchangeable

Each protocol is chosen for a different communication need:

**REST** is used for synchronous, resource-oriented external APIs (catalog and order services). It is the right default when the caller needs an immediate response and when the interface is consumed by browsers, mobile apps, or third-party clients that expect standard HTTP semantics and status codes.

**gRPC** is used for synchronous service-to-service calls where performance and strict contracts matter. When `order-service` calls `stock-service` to check and reserve inventory, it needs a low-latency binary protocol, strongly-typed request/response (defined in `stock.proto`), and a guarantee that the call either succeeds or fails before the order is accepted. HTTP/2 multiplexing and protobuf serialization make this significantly faster than REST for internal calls.

**Kafka** is used for asynchronous, fire-and-forget events. Once an order is created, `order-service` publishes `order.created` to a topic and moves on — it does not care when `notification-service` processes it, or whether it is slow, restarting, or temporarily down. Kafka decouples producers from consumers, buffers messages if a consumer lags, and makes it trivial to add more consumers (analytics, billing, etc.) without touching the producer.

**GraphQL** is used for flexible, read-only aggregation. `query-service` fetches data from multiple REST services and exposes a single typed schema. Clients specify exactly which fields they need, eliminating over-fetching. This is the right layer for a frontend that wants a unified view of products and orders without making multiple REST calls and merging them client-side.

## Run everything in Docker

`deploy/compose.yml` starts the whole application behind one gateway, on port 8081 by default:

| Address | Content |
|---|---|
| http://localhost:8081 | Dashboard |
| http://localhost:8081/api/catalog/products | Products |
| http://localhost:8081/api/orders | Orders |
| http://localhost:8081/graphql | GraphQL playground |
| http://localhost:8081/swagger/catalog/ and `/swagger/orders/` | API documentation |
| http://localhost:8081/health | `OK` when everything works |
| http://localhost:8081/version | Version and environment |

```bash
make images                                          # Compile the code and build the six images
DB_PASSWORD=local docker compose -f deploy/compose.yml up -d --wait
```

`--wait` returns when every service is healthy. Set `GATEWAY_PORT` to use another port and `VERSION` to choose the image tag.

### Staging and production

Both use this same file, each with its own settings, database and network, so they can run at the same time:

| Environment | Settings | Address |
|---|---|---|
| Staging | `deploy/staging.env` | http://localhost:8081 |
| Production | `deploy/production.env` | http://localhost:8082 |

```bash
export DB_PASSWORD=...           # not in Git; Jenkins takes it from its credentials
export DOCKER_BRIDGE=127.0.0.1   # only with Docker Desktop (Mac or Windows)
VERSION=1.0.12 deploy/deploy.sh staging
```

The script downloads the images, runs the migrations, waits for the health checks, then runs a quick test (`deploy/smoke.mjs`). It fails if one of them fails. The pipeline uses the same script.

To deploy to production, choose `production` in **Build with Parameters**. After staging, the pipeline waits up to 15 minutes for an approval, then deploys the same images. In production the script also:

- saves the database before the update, and keeps the last five backups;
- brings back the previous version if the new one fails. The build is still red.

Going back does not undo the changes to the database tables, because orders made since then would be lost. A migration must therefore also work with the previous version. To restore a backup by hand, which **replaces all the data** of production:

```bash
docker exec shop-production-postgres-1 ls /backups
docker exec shop-production-postgres-1 pg_restore -U postgres --clean --if-exists --single-transaction -d tp_microservices /backups/NAME.dump
```

PostgreSQL keeps the password of its first start: to change it later, change it in the database too.

The five services share the `Dockerfile` at the root. The gateway and dashboard use `gateway/Dockerfile`.

## Run on Kubernetes (optional)

The same images also run in a local [kind](https://kind.sigs.k8s.io) cluster, with one namespace per environment. It needs Docker, `kind`, `kubectl` and about 3 GB of free memory.

```bash
make k8s-up                                    # create the cluster
make k8s-deploy ENV=staging VERSION=1.0.12     # http://localhost:8083
make k8s-deploy ENV=production VERSION=1.0.12  # http://localhost:8084
make k8s-down                                  # delete the cluster and its data
```

The images come from Docker Hub. To use images built on this PC, run `make k8s-load VERSION=...` before deploying.

- **Update without a pause:** the old version stops only when the new one is ready.
- **Automatic rollback:** if the new version is not ready or not healthy, the previous one comes back and the command fails. Changes to the database tables are not undone.
- **Isolation:** each environment has its own database, password and Kafka, and a network rule blocks connections from one to the other.
- **Access:** the scripts only use `k8s/kubeconfig`, never `~/.kube/config`.

`k8s/base` holds the files shared by both environments; `k8s/staging` and `k8s/production` hold the differences.

### Deploy from the pipeline

After `make k8s-agents` and `make setup` (see below), choose `kubernetes` for `PLATFORM` in **Build with Parameters**. Staging, the approval and production then work as usual, but in the cluster: staging on port 8083, production on port 8084. `docker` stays the default.

A temporary pod runs `k8s/k8s.sh deploy`. Its account (`k8s/agents/deployer.yaml`) can only change the `staging` and `production` namespaces, so Jenkins stores no administrator access to the cluster. Unlike `deploy/deploy.sh`, it does not save the database before an update of production.

### Temporary Jenkins agents

Jenkins can also run a build in a new pod, deleted at the end. Jenkins must be running:

```bash
make k8s-agents   # create the account of Jenkins in the cluster
make setup        # restart Jenkins with it
```

The pod is described in `k8s/agents/pod.yaml`. Jenkins runs two at the same time, with 2 GB each. The account of Jenkins only manages the pods of the `jenkins-agents` namespace, which refuses root and privileged pods. `linux-agent` and `docker-agent` stay in place, and the pipeline works without the cluster.

## Monitoring

Prometheus and Grafana watch Jenkins, staging and production. Start them with:

```bash
cd monitoring && docker compose up -d
```

| Address | Content |
|---|---|
| http://localhost:3000 | Grafana, opens on the Jenkins dashboard (user `admin`, password `admin` unless `GRAFANA_PASSWORD` is set) |
| http://localhost:3000/d/shop | Shop dashboard: services, requests, errors, response time and orders. Choose staging or production at the top |
| http://localhost:9090/targets | `jenkins` and the eight `shop` targets must be UP |
| http://localhost:9090/alerts | Jenkins down, agent offline, builds waiting too long, environment down, high error rate |

Prometheus reads Jenkins at `host.docker.internal:8090/prometheus/`. The build counts restart from zero when Jenkins restarts.

It reads the services through the gateway of each environment, at `host.docker.internal:8081/metrics/...` for staging and `:8082` for production.

## Windows agent (optional)

A Windows virtual machine that runs the unit tests of one service, to prove that the code also works on Windows. Terraform creates it, and Windows installs itself without any question.

It needs a Linux PC with KVM, libvirt, Terraform and `xorriso`, 4 GB of free memory, 15 GB of disk, and a [Windows 10 ISO](https://www.microsoft.com/software-download/windows10ISO). Jenkins must be running.

```bash
make windows-agent ISO=/path/to/Win10.iso   # the first time: installs Windows
make windows-agent                          # later: starts it again
make windows-agent-stop                     # switches it off and frees its memory
make windows-agent-remove                   # deletes it
```

The first start takes about 10 minutes, the next ones less than a minute.

The pipeline does not need it: when the agent is offline, its stage is skipped. Windows is not activated, and its updates are off, so use it only for these tests.
