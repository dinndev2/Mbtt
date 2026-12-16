# Render deployment

The API runs as a Rails web service in Render's Singapore region. The blueprint
at [`render.yaml`](../render.yaml) configures the web service only. It does not
create a database or choose a database plan. PostgreSQL is supplied through
`DATABASE_URL`; the primary database and the separate Solid Cache, Queue, and
Cable migration sets use that durable PostgreSQL database. Local development
and tests continue to use SQLite.

## Initial setup and deploy

1. Create a Render PostgreSQL database in Singapore, or select an existing
   compatible PostgreSQL database. Keep it in the same region as the web
   service and copy its internal connection URL into the service's
   `DATABASE_URL` secret. This project does not provision a paid database.
2. In Render, create a Blueprint from the repository and review `render.yaml`.
   Supply `DATABASE_URL` and `RAILS_MASTER_KEY` when prompted. The master key is
   the existing production key used to decrypt Rails credentials. Do not add
   `backend/config/master.key` to Git or put key contents in this document.
3. Confirm the deployment environment has `RAILS_ENV=production`,
   `RAILS_LOG_TO_STDOUT=true`, `RAILS_LOG_LEVEL=info`, and
   `RAILS_SERVE_STATIC_FILES=true`. The blueprint sets these values.
4. Deploy. Render installs the bundle and precompiles assets, runs
   `bundle exec rails db:migrate` as the release command, then starts Puma.
   Render checks `GET /health`; the endpoint returns success only when a real
   database query succeeds. Keep `/up` available as the app-process check.
5. After the deploy, confirm the service is live and request `/health` on the
   Render-provided service address. Add the actual URL to the pending location
   in the root README only after deployment; this repository does not yet claim
   a live deployment URL.

The database URL and master key are operator-supplied secrets. Set or rotate
them in the Render dashboard's environment settings, not in YAML, Git, build
logs, or this repository. `RAILS_MASTER_KEY` is ignored as a secret value here;
the existing `backend/config/master.key` remains gitignored.

## PostGIS (when required)

PostGIS is supported for Render PostgreSQL 13 and newer. To enable it, open the
database's SQL console and run:

```sql
CREATE EXTENSION IF NOT EXISTS postgis;
```

Do this on the target database before deploying application migrations that
depend on PostGIS. The current application configuration does not require
PostGIS, so enabling the extension is optional until spatial columns or
queries are introduced.

## Operations

- **Logs:** open the web service in Render and use its Logs view. Rails logs to
  standard output; set `RAILS_LOG_LEVEL` in the environment for a different
  verbosity, then redeploy/restart as Render directs.
- **Production console:** use the service's Shell in the Render dashboard and
  run `bundle exec rails console`. Treat console writes as production changes;
  do not paste credentials or secret values into commands or logs.
- **Rollback:** from the service's Deploys page, roll back to the last known
  good deploy, or redeploy the previous known-good commit. Check the release
  logs and `/health` afterward. A code rollback does not undo database schema
  changes. Keep migrations backward-compatible with the previous release and
  use a forward migration to correct an applied migration rather than assuming
  an unsafe schema rollback.
- **Database changes:** the release command runs migrations before the new web
  process starts. Review and test migrations before merging; never make a
  destructive schema change in the same release that first stops using the
  old shape.

## Free-tier limitations

Render free web services can spin down while idle, so the first request after
idle may have a cold-start delay. Render's free PostgreSQL hosting is limited
to 30 days; an upgrade is required after that period to retain service. Do not
treat a free database as durable long-term production storage. Before launch,
choose a persistent database arrangement and budget based on current Render
pricing and retention terms. No paid database is provisioned by this blueprint.
