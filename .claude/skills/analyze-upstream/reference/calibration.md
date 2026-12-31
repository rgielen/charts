# Calibration

What a chart is built on, what the drift being hunted actually looks like, and how
to tell a real gap from noise. Read before judging a candidate. Everything here is
about `manifest-llm-gateway` unless a heading names another chart.

## The chart's load-bearing assumptions about the image

`chart_audit.py` checks each of these. They are here so a failure is
recognisable rather than merely red.

| Assumption | Where the chart depends on it | If it breaks |
| --- | --- | --- |
| `packages/backend/dist/database/migrate.js` exists | `templates/migration-job.yaml` runs it as the container argument | The pre-upgrade hook fails and blocks every release |
| Runs as UID 65532 | `podSecurityContext.runAsUser` | Pods fail to start, or run as the wrong user |
| Listens on 2099 | `manifest.port`, the Service, every probe | Probes fail, the rollout never becomes ready |
| Entrypoint is `node`, argument is a script path | The migration Job replaces the argument | The Job runs the server instead of migrating, and never exits |
| No shell in the image | The Helm test pod uses a separate curl image; probes are `httpGet`, never `exec` | Nothing breaks, but the reason for that design is gone and it can be simplified |
| `/api/v1/health` answers, and 503s while draining | All three probes | Readiness stops matching reality; drains cut connections |

## Three worked examples of the drift being hunted

**A pinned default moved, with no variable added or removed.** Between upstream
6.18.0 and 6.19.1, `DB_POOL_MAX` went 30 → 10 and `AUTH_DB_POOL_MAX` 10 → 5. The
chart pins both in `values.yaml`. No name-level diff notices this; only comparing
the upstream's default against the chart's pinned value does. **This is the
motivating case — look for it first.**

**A setting the upstream reads and documents nowhere.** `MIGRATION_DATABASE_URL`
is read by `packages/backend/src/database/datasource.ts` and appears in neither
`.env.example`. It matters: the migration entry point takes a *session*-scoped
advisory lock, which a transaction pooler does not preserve. Found only by reading
the source. Neither is `app.config.ts` a complete list: until 6.26.1 the proxy's
rate limits were constants in `proxy-rate-limiter.ts`, and when they became
`MANIFEST_RATE_MAX_REQUESTS` and `MANIFEST_IP_RATE_MAX_REQUESTS` they were read
there, not in the config file. `chart_audit.py` therefore scans the
`upstream-source-roots` for every `process.env` read and lists the ones no
documented source accounts for, with the file that reads each. That file is the
only documentation such a setting has; read it before classifying.

**Behaviour with no configuration surface at all.** Better Auth's tables are
created on module init through a separate, unlocked code path with no CLI, so a
first install with several replicas races on `CREATE TABLE`. Nothing in any
`.env.example` hints at it. Changes like this show up in migration files and boot
services, not in configuration.

See the `manifest-migration-paths` project memory for the full findings.

## Classifying an unmodelled upstream setting

`chart_audit.py` reports every variable the upstream reads that the chart neither
emits nor documents. Most are legitimate omissions. Sort them:

- **Cloud-only** — billing, plans, marketing. `STRIPE_*`, `PLAN_LIMIT_*`,
  `ANNOUNCE_APP_URL`. Not for a self-hosted chart. Worth
  one line saying so, not a value.
- **Set by the image already** — `BIND_ADDRESS`, `NODE_ENV`. Emitting them again
  adds a way to break the deployment.
- **Development-only** — `FRONTEND_PORT`, `MANIFEST_FRONTEND_DIR`,
  `MANIFEST_EMBEDDED`. Dead in a production image.
- **Legacy fallbacks** — `MAILGUN_API_KEY`, `MAILGUN_DOMAIN`,
  `NOTIFICATION_FROM_EMAIL`. Superseded by the `EMAIL_*` path the chart models.
  Modelling both invites a configuration that contradicts itself.
- **Genuinely operational, and a real candidate** — anything touching timeouts,
  pools, storage, auth, migrations or the proxy path. `STREAM_IDLE_TIMEOUT_MS` and
  `BACKFILL_DATABASE_URL` are current examples.

A setting whose category you cannot determine is `uncertain`, not "probably
cloud-only".

## What the chart deliberately does not do

Do not propose these back. They were decided, with reasons:

- **No bundled PostgreSQL.** The database is external so its backup and major
  upgrade stay visible.
- **No generated secrets.** ArgoCD renders without `lookup`, so a generated value
  would rotate on every sync and take every stored provider credential with it.
- **No NetworkPolicy.** A gateway needs egress to every provider.
- **No distributed rate limiting.** The upstream's throttler is in-memory per
  process; a shared store would be upstream work, not chart work.
- **`runMigrationsOnBoot: false` with more than one replica is refused.** The boot
  path takes no advisory lock, and a pending `CREATE INDEX CONCURRENTLY` waits on
  the replicas blocked on that lock. Observed hanging indefinitely.

## Where the numbers live

- Pinned upstream defaults: `manifest.database.poolMax`, `.authPoolMax`,
  `manifest.proxy.*`, `manifest.throttle.*`, `manifest.shutdownDrainMs`,
  `manifest.migrations.job.activeDeadlineSeconds`.
- Enums that can go stale: `manifest.email.provider`,
  `manifest.recordings.storage`, `manifest.mode`.
- The mapping table in `README.md.gotmpl` is the chart's claim to be complete;
  every environment variable is spelled out in full so the audit can check it.

## hermes-webui

What the chart relies on, beyond its entry in `IMAGE_CONTRACTS`. All of it is in
`docker_init.bash`, which is why that file is a watch path:

| Assumption | Where the chart depends on it | If it breaks |
| --- | --- | --- |
| The entrypoint skips seeding `/app` when `/app/server.py` exists | the `seed-app` init container | Its `cp -a` fails on the root-owned volume, and the pod never starts |
| `WANTED_UID` and `WANTED_GID` are compared with the running user | `plainEnv` derives them from `podSecurityContext` | Any UID but 1024 stops working |
| The server runs as `python server.py` | the `preStop` hook finds the process by that command line | Pods sit out their whole grace period and are killed |
| `/health` answers without a login | all three probes and the Helm test | The rollout never becomes ready |
| `HERMES_WEBUI_SHUTDOWN_DRAIN_SECONDS` bounds the drain | the grace period is computed from it | Running chats are cut off |

About 120 variables are read and not modelled, on purpose: the chart models what a
cluster operator has to touch, and `extraEnv` reaches the rest. `--audit` lists them
all; only names touching login, proxy trust, storage paths, ports or shutdown are
candidates. For a version bump, look at the names the drift check calls new.
