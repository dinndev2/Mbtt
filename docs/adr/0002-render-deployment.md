# 0002 - Rails production runs on Render with PostgreSQL

Status: accepted
Supersedes: -

## Context

The Rails API uses SQLite for local development and tests. Production needs a database reachable by both the web service and the release migration process. Render runs a pre-deploy command on a separate instance that cannot access an attached persistent disk, so disk-backed SQLite cannot safely provide the production primary database for this release workflow. The app serves users in the Philippines, making region choice relevant. The production configuration already enforces HTTPS and logs to standard output.

## Decision

Deploy the Rails API from `backend/` on Render, with a Render-managed PostgreSQL database in Singapore. Supply the managed database connection through `DATABASE_URL`, run `bin/rails db:migrate` as the pre-deploy command, and use `/health` as the database readiness check. Set `RAILS_MASTER_KEY` through Render's secret environment settings, not in the Blueprint or repository. Retain SQLite for local development and tests. Use in-process cache and job adapters and Action Cable's async adapter so production needs no additional persistent databases. The web service and database use paid plans; the Blueprint does not rely on a free database or persistent disk.

## Alternatives considered

- **Keep production SQLite on a Render disk:** rejected because the pre-deploy migration instance cannot access the web service's attached disk. Running migrations against a local, ephemeral SQLite file would not migrate the database used by the app.
- **Self-managed PostgreSQL on a VPS:** rejected because it adds database patching, backups, monitoring, and operational responsibility beyond this managed deployment.
- **Another managed application platform or database:** no current requirement justifies changing providers; reassess if Singapore availability, measured regional latency, cost, or required database capabilities are unacceptable.

## Tradeoffs and consequences

- **Release behavior:** The managed PostgreSQL connection is available to the separate pre-deploy process, making release migrations run against the same production database as the app. Keep migrations backward compatible with the currently deployed code; rolling back a web deploy does not reverse a database migration.
- **Durability and operations:** PostgreSQL is independent of the web service filesystem and supports the release workflow, but database durability still depends on the selected plan's backup, retention, and recovery features. Confirm those features and verify backups before production data changes; this decision does not claim a backup configuration has been tested.
- **Region:** Singapore is selected as a nearby option for the Philippines. Resource availability and end-user latency have not been measured or verified; validate both before launch.
- **Cost:** The web service and managed PostgreSQL database require paid plans, and Render pre-deploy commands require paid compute. Free offerings have limitations and must not be treated as a durable production database. Verify current prices, capacity, and plan terms before provisioning; this ADR makes no free-tier promise.
- **Adapter tradeoff:** Production now requires the `pg` adapter and `DATABASE_URL`; SQLite remains the simpler local/test adapter. Verify future schema changes against PostgreSQL rather than relying on SQLite-specific behavior.
- **Process-local services:** Memory cache, async jobs, and async cable avoid extra persistent database resources, but cache contents and queued jobs are not durable across restarts, and broadcasts do not span separate processes. Adopt managed durable services before requiring those guarantees or scaling the web service horizontally.

## Revisit when

Reassess if measured API p95 latency from the Philippines exceeds 500 ms over a seven-day window, Singapore is unavailable, the chosen plan's verified backup/capacity or price is unacceptable, or durable jobs, cross-process broadcasts, or horizontal scaling become requirements.
