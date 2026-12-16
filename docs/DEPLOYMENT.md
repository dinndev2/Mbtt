# Render deployment

The Rails API in `backend/` is deployed as a Render web service from the Blueprint in `render.yaml`. Production uses a Render-managed PostgreSQL database. Render injects its connection string as `DATABASE_URL`; SQLite remains the local development and test database. The Blueprint runs `bin/rails db:migrate` as a pre-deploy release command and checks `/health`.

## First deployment

1. Push the repository to a Git provider supported by Render. Create a Blueprint instance from this repository and select the branch to deploy.
2. Review the `mbtt-api` web service and `mbtt-db` PostgreSQL resource from `render.yaml`. Both are configured for Singapore. The Blueprint selects paid plans. Confirm current regional availability, plan requirements, capacity, pricing and database backup options in Render before creating resources.
3. Set `RAILS_MASTER_KEY` as a secret in the Render service environment settings. Use the key belonging to the Rails credentials file used for production. Do not commit `backend/config/master.key`, put the key in `render.yaml`, or paste it into logs or this runbook. The Blueprint intentionally leaves this value unsynchronized so it is entered in the dashboard.
4. Confirm the service's `DATABASE_URL` is sourced from the `mbtt-db` database connection string. Do not copy the connection string into the repository. Render's managed PostgreSQL service is reachable by the separate pre-deploy instance, unlike an attached persistent disk.
5. Create the Blueprint resources and deploy. Render runs `bin/rails db:migrate` before starting the web process. Watch the build, pre-deploy, and deploy logs until the deploy finishes successfully. The database must exist and both environment variables must be configured before a release can boot.

Later pushes to the configured branch deploy through Render. To deploy another branch or commit, select it in the Render dashboard and verify the resulting deploy. Keep secret values in Render environment settings.

## Verify HTTPS and health

Render provides the public service URL after the first successful deploy. Replace `<service-host>` below with that assigned host, without inventing or assuming a URL before Render provides one:

```sh
curl -i https://<service-host>/health
```

A healthy response is HTTP 200 with `{"status":"ok","database":"ok"}`. The endpoint executes a database query. Database connection failures return HTTP 503 with `{"status":"error","database":"unavailable"}`. Confirm HTTPS is active and an HTTP request redirects to HTTPS; Rails production has `config.force_ssl = true`. After verifying the actual public URL, record it in the `Live Render URL` line in the root `README.md`.

## Logs and production console

Use the Render service Events page to review deploy status and its Logs page to inspect build, pre-deploy, runtime, and request logs. Rails sends logs to standard output and suppresses `/health` probe log noise. Never copy credentials or database connection strings into support messages.

For one-off production inspection, open the service's Shell in the Render dashboard and run `bin/rails console` from the service root. Treat this as a live production console: prefer read-only inspection, review any write before executing it, and exit when finished. Shell availability depends on the selected plan.

## Rollback and database safety

In the Render dashboard, select the last known-good deploy from the service's deploy history and roll back to it. Confirm the selected deploy completes, then repeat the HTTPS and `/health` checks. A code rollback does not undo a PostgreSQL migration, and the database is shared by old and new releases. Keep migrations backward compatible with currently deployed code; do not assume a destructive migration can be reversed safely.

Before a schema or data change with rollback risk, confirm the managed database's backup and recovery options for its current plan, and take and verify an appropriate backup. A deploy rollback is not a database restore. If a failed release ran a migration, inspect the migration and live schema before deciding whether to roll code back or fix forward. Use Render's documented database recovery process when data restoration is necessary; never delete or replace the database as a routine rollback step.

## Plans, region, and limitations

The Blueprint uses a paid starter web service and a paid managed PostgreSQL plan. Render pre-deploy commands require paid compute. Do not change either resource to a free tier for a production deployment: free resources have service, persistence, capacity, or lifetime limitations that are unsuitable as a durable production database and a dependable release foundation. Confirm current Render plan terms, database capacity, backup/retention features, and pricing before provisioning, since provider offerings change. This Blueprint does not promise a free persistent database.

Singapore is selected as a nearby region for users in the Philippines, but this does not establish actual latency or availability. Verify both resources are available there and measure latency from the intended users before launch. The production cache and job queue are in-process, and Action Cable uses its async adapter; this avoids additional database services but does not provide durable queued jobs or cross-process broadcasts. The current foundation should remain a single web service instance until a separate scaling and job-processing design is adopted.

## Public URL

The live URL is intentionally unassigned in this repository. After Render assigns the service URL and the HTTPS and health checks pass, update the `Live Render URL` line in the root `README.md`. No live URL or deployment has been verified yet.
