# ocl

[OCL (Open Concept Lab)](https://openconceptlab.org) terminology server. Upstream publishes only a
docker-compose.yml; this chart reproduces it on Kubernetes.

## What it deploys

| Workload        | Kind        | Notes                                                |
| --------------- | ----------- | ---------------------------------------------------- |
| `api`           | Deployment  | oclapi2 (gunicorn), port 8000                        |
| `web`           | Deployment  | oclweb2 (nginx), port 4000                           |
| `worker-*`      | Deployments | Celery workers, one per key of `workers`             |
| `beat`          | Deployment  | Celery beat                                          |
| `redis`         | StatefulSet | broker, result backend and cache                     |
| `elasticsearch` | StatefulSet | single node, security off                            |

## Prerequisites

- PostgreSQL, with the extensions `btree_gist`, `pg_trgm`, `btree_gin`, `unaccent` and a user that
  has `CREATE` on schema `public`.
- A Secret (`secretName`) with `API_SUPERUSER_PASSWORD` and `API_SUPERUSER_TOKEN`. Both are
  required: oclapi2 falls back to publicly documented defaults.
- A Secret with the database password (`database.passwordSecret`).
- A ReadWriteMany StorageClass for the uploads volume (`uploads.storageClass`).
- KEDA if `keda.enabled`; Stakater Reloader if `reloader.enabled`.

## Exposing it

Nothing is exposed by default. Enable `ingress.<api|web>` or `httpRoute.<api|web>`, and set
`networkPolicy.ingressCidrs` to the range the traffic arrives from.

## External Redis and Elasticsearch

Both run in-cluster by default. Set `redis.enabled=false` with `externalRedis.*`, or
`elasticsearch.enabled=false` with `externalElasticsearch.*`, to use your own. oclapi2 has no Redis
TLS, so a Redis that requires in-transit encryption will not work.

## Behaviour worth knowing

- Django's `SECRET_KEY` is hardcoded in oclapi2's `core/settings.py`. It is public, and setting an
  environment variable or Secret does not change or rotate it. Resolve this before any production
  use.
- The API runs migrations and seed commands on **every** start, so startup is slow.
- `setup_superuser` resets the `ocladmin` password and token from the Secret on every start. Rotate
  them in the Secret, not in the UI.
- Gunicorn runs 4 workers, hardcoded in upstream's `startup.sh` (`WEB_CONCURRENCY` is ignored), and
  each loads the whole app, enough to OOM a 2Gi limit on boot. `api.gunicornWorkers` rewrites that
  `--workers` flag before running `startup.sh`; if a new image drops the line, the API exits with an
  error instead of silently running 4. The lasting fix is upstream: oclapi2 reading `WEB_CONCURRENCY`.
- The search index is not created on boot. After the first install:

  ```bash
  kubectl -n <namespace> exec deploy/<release>-api -- python manage.py search_index --rebuild -f --parallel --use-alias
  ```

## Values

| Key                          | Default           | Description                                          |
| ---------------------------- | ----------------- | ---------------------------------------------------- |
| `imageRegistry`              | `""`              | Prefix for all images, e.g. a pull-through cache     |
| `images.*`                   | see `values.yaml` | Repository and tag of the four images                |
| `environment`                | `production`      | Anything but `development` runs gunicorn             |
| `hosts.web`, `hosts.api`     | `*.example.com`   | Public hostnames                                     |
| `database.*`                 |                   | Host, port, name, user and password Secret           |
| `secretName`                 | `ocl`             | Secret with the superuser password and token         |
| `extraEnv`                   | `[]`              | Extra env for API, workers and beat                  |
| `api.gunicornWorkers`        | unset (4)         | Gunicorn workers of the API                          |
| `semanticSearch.enabled`     | `false`           | Load the language model and encoder                  |
| `reloader.enabled`           | `false`           | Restart oclapi2 workloads on Secret changes          |
| `keda.*`                     | disabled          | Cron scaling of every workload; removes `replicas`   |
| `workers.<name>.*`           | three workers     | `queues`, `concurrency`, `uploads`, `resources`      |
| `uploads.*`                  | `10Gi`            | Shared uploads volume                                |
| `elasticsearch.*`, `redis.*` | enabled           | Storage, memory and resources                        |
| `externalElasticsearch.*`    |                   | Used when `elasticsearch.enabled=false`              |
| `externalRedis.*`            |                   | Used when `redis.enabled=false`                      |
| `ingress.*`                  | disabled          | `className`; per component annotations and TLS       |
| `httpRoute.*`                | disabled          | Per component Gateway API routes                     |
| `networkPolicy.*`            | enabled, no CIDRs | `ingressCidrs` allowed to reach the API and the UI   |
