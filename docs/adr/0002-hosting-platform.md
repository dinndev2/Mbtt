# 0002 - Host the API and production database on Render

Status: accepted
Date: 2026-12-09
Supersedes: -

## Context

The Rails API serves users in Masbate, Philippines, and needs production persistence that survives deploys and supports PostGIS for geospatial queries. Production should avoid operating a database server and place the service and database near its users. Render, Fly.io, and Railway each offer Singapore placement and a PostGIS-capable PostgreSQL option, but differ in their managed-service defaults, operational setup, and billing models.

## Decision

Deploy the Rails API as a Render web service and its production database as managed Render Postgres in Singapore. Enable PostGIS with `CREATE EXTENSION postgis;`. Use paid production compute and database plans; do not rely on Render's free instances for production.

## Alternatives considered

| Provider | PostGIS and operations | Cost model and tradeoff | Singapore placement |
| --- | --- | --- | --- |
| **Render (chosen)** | Managed Postgres supports PostGIS; enable it using `CREATE EXTENSION`. The Blueprint-managed service and database keep provisioning and deployment configuration together. ([extensions](https://render.com/docs/postgresql-extensions), [Postgres](https://render.com/docs/postgresql-creating-connecting), [Blueprint spec](https://render.com/docs/blueprint-spec)) | Production requires paid service and database plans. Free web services spin down after 15 minutes idle and take about a minute to wake; free Postgres expires after 30 days and is not suitable for production. Actual monthly cost depends on selected resources and usage. ([free-plan limits](https://render.com/docs/free)) | Supported for services and datastores. ([regions](https://render.com/docs/regions)) |
| **Fly.io** | Managed Postgres has optional PostGIS support, backups and operations are part of its managed offering. App and database placement and attachment use Fly-specific region settings and tooling. ([Managed Postgres](https://docs.fly.io/postgres/create-and-connect)) | Usage-based billing gives control over machine size and running time; auto-stop can reduce compute use but introduces wake-up latency. Managed Postgres is billed separately. Forecast cost from the chosen Singapore resources and expected usage. ([pricing](https://docs.fly.io/about/pricing), [auto-stop](https://docs.fly.io/launch/autostop-autostart)) | Singapore (`sin`) supports both app machines and Managed Postgres. ([regions](https://docs.fly.io/reference/regions)) |
| **Railway** | Its maintained PostgreSQL image includes PostGIS. The default database is a single node; high availability, backups or point-in-time recovery, and connection pooling require additional configuration. ([PostgreSQL](https://docs.railway.com/databases/postgresql)) | A monthly plan fee is applied toward usage, with additional charges based on consumed resources. Actual cost depends on the selected plan and workload. ([pricing](https://docs.railway.com/pricing)) | Southeast Asia Metal is in Singapore. ([regions](https://docs.railway.com/deployments/regions)) |

Render is the best fit for this API because its managed Postgres provides the required extension and its Blueprint can describe the web service and database together, while Singapore is available for both. Fly.io and Railway meet the core extension and location needs, but their deployment and managed-database configuration offer no advantage that justifies choosing another platform for this small service. Pricing is workload-dependent across providers, so the selection is based on operational simplicity rather than an unverified claim that Render is cheapest.

## Consequences

- Easier: one provider provisions the API and durable PostgreSQL; Singapore placement keeps the application and database geographically close to Masbate users.
- Harder: the production service and database require paid plans. A free Render web service can delay the first request by about a minute after idle time, so avoiding cold starts costs money. Region changes for an existing Render service or database require creating a replacement and migrating configuration or data.
- Revisit when: the measured monthly Render bill exceeds the budget approved before production launch, or API p95 latency from Masbate exceeds the agreed service latency objective for seven consecutive days; compare providers again using measured workload and latency.

## References

- Render, [Regions](https://render.com/docs/regions), [Supported Postgres extensions](https://render.com/docs/postgresql-extensions), [Free instance limitations](https://render.com/docs/free).
- Fly.io, [Managed Postgres](https://docs.fly.io/postgres/create-and-connect), [Regions](https://docs.fly.io/reference/regions), [Resource pricing](https://docs.fly.io/about/pricing).
- Railway, [PostgreSQL](https://docs.railway.com/databases/postgresql), [Regions](https://docs.railway.com/deployments/regions), [Pricing](https://docs.railway.com/pricing).
