# Production deployment

The API is deployed as a native Ruby service on Render with managed PostgreSQL
in Singapore. The service and database are defined in the repository-root
[`render.yaml`](../render.yaml) Blueprint. The frontend is not deployed by this
Blueprint. Singapore is the nearest supported Render region to Masbate, which
keeps API and database traffic in the same region and limits round-trip latency.

## Provisioning and secrets

1. Connect the repository to Render and create resources from `render.yaml`.
   Keep the web service and PostgreSQL database in Singapore.
2. Set `RAILS_MASTER_KEY` to the value from `backend/config/master.key` in the
   Render service environment. The Blueprint prompts for it and does not store
   the secret in source control. Do not commit the key or put it in the
   Blueprint.
3. `DATABASE_URL` is linked to the managed database's private connection string
   by the Blueprint. Do not copy the external connection string into the
   application environment.
4. Confirm `RAILS_ENV=production`. The application retains SQLite for local
   development and tests; production primary, cache, queue and cable databases
   use the managed PostgreSQL URL.

The Blueprint disables automatic deploys. Trigger a deploy manually after
reviewing changes and their checks. Re-enable automatic deploys only after the
repository's CI checks are established as a deployment gate.

## PostGIS

Render Postgres supports PostGIS on PostgreSQL 13 and later. The application
does not need the extension for its current schema; enable it if spatial
database features are introduced. Use the database's **PSQL Command** from the
Render dashboard to connect, then run:

```sql
CREATE EXTENSION IF NOT EXISTS postgis;
SELECT PostGIS_Full_Version();
```

The first statement enables the extension in the application database. The
second returns the installed PostGIS and PostgreSQL versions. Keep extension
creation as a documented database setup step rather than expecting application
migrations to install system extensions.

## First deploy and later deploys

The first deploy builds the Rails API and runs `bin/rails db:prepare` as the
release command before starting Puma. Rails prepares the configured primary,
cache, queue and cable databases, whose production configurations all use the
managed `DATABASE_URL`. Review the release logs and do not route traffic if
database preparation fails.

For subsequent releases, inspect the change and CI results, then trigger a
manual deploy from Render. The release command runs before the new service
starts. Use backward-compatible schema changes when the previous application
version may still serve requests during a deploy.

## Smoke checks and operations

After a deploy, check the service over HTTPS:

```sh
curl -i https://YOUR-SERVICE.onrender.com/health
```

Expect HTTP 200 and `{"status":"ok","database":"ok"}`. The health endpoint
executes a database query, so a database outage returns HTTP 503 and an error
status. Also request an API endpoint that exercises the data loaded for the
application before announcing the release.

Application and release output is written to STDOUT and is available in the
Render service's **Logs** view. To open a production Rails console, use Render's
service shell and run `bin/rails console` from the `backend` root directory.
Do not print or share environment variables containing secrets.

## Rollback and limits

Use Render's **Rollback** action to restore the last known-good application
deploy, then verify `/health` and an API request. A code rollback does not
reverse database migrations or restore deleted data. Before a destructive or
irreversible schema migration, take a database backup and prepare a forward
fix or a separately reviewed data recovery procedure. Restore a database
backup only when the required point-in-time/data recovery is understood, since
restoring can discard writes made after that backup.

The API service in the Blueprint uses a paid compute plan because Render's
pre-deploy release command is available for paid web services. Render's free
web services can sleep when idle and incur a cold-start delay; free services
also cannot run this release command. Moving to free compute therefore needs a
deliberate alternative for applying migrations before startup, not simply a
plan change. PostgreSQL storage and compute are separate managed resources and
may have their own charges and retention limits; check current Render pricing,
backup and free-tier terms before provisioning production.
