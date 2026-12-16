# MBTT architecture and hosting

## Client stack

The frontend is TypeScript and React, and the backend is a Rails API. A web app is the first target because travellers and local users should be able to open it on a phone without installing an app. Keep the interface lightweight and focused on getting transport information quickly.

## Hosting decision

Status: proposed

### Context

The Rails API needs a durable production database, and the hosting choice must support PostGIS for future spatial features. Most users are on Masbate Island and may have a slow mobile connection, so the API and database should run in a nearby supported region. Keep the application and database deployment repeatable from repository configuration.

### Decision

Use a Render native Ruby service and managed PostgreSQL in Singapore. Render supports PostGIS on PostgreSQL 13 and later, and lists Singapore as a supported region. Enable the `postgis` extension before introducing schema features that depend on it. Keep the service and database in the same region. The repository Blueprint defines the service and release-time database preparation; the release command requires a paid web-service plan.

### Alternatives considered

- **Fly.io Managed Postgres:** Fly now offers managed PostgreSQL with optional PostGIS and has a Singapore region. It is a viable alternative, not a self-managed-only PostGIS option. Render is selected to keep this application's service, database, and release configuration in one Render Blueprint rather than split across Fly-specific application and database setup.
- **Railway PostgreSQL:** Railway's official PostgreSQL image includes PostGIS and connects services through environment references. Its default PostgreSQL service is a single node; high availability and backup features require additional configuration. Render's Blueprint already expresses the selected application and database resources together.

### Consequences

- Easier: the hosted database supports future spatial queries without operating a PostGIS server, and the API and database can be colocated in Singapore.
- Harder: Render's release-time migration command requires a paid web-service plan, and the database has a separate cost. Free web services can sleep when idle, so they are not the selected production configuration.
- Revisit when: a requirement calls for a region closer to Masbate than Singapore, multi-region serving, or a different database availability/cost target.

### Sources

- [Render Postgres extensions](https://render.com/docs/postgresql-extensions) and [Render regions](https://render.com/docs/regions).
- [Fly.io Managed Postgres](https://docs.fly.io/postgres) and [supported extensions](https://docs.fly.io/postgres/extensions).
- [Railway PostgreSQL](https://docs.railway.com/databases/postgresql).
- Deployment procedure and current plan limitations: [docs/DEPLOYMENT.md](../DEPLOYMENT.md).
