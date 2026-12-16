# 0002 - Deploy on Render

Status: proposed
Supersedes: -

## Context

The production API needs PostgreSQL with PostGIS, while local development and tests remain on SQLite. Masbate users need a nearby service region. Production releases also need a reliable place to run database migrations, and the database must not expire with a free-tier limit.

## Decision

Host the production web service and managed PostgreSQL database on Render in Singapore. Use a paid web-service plan so the release migration command can run, and a durable paid database rather than a free database that expires.

## Alternatives considered

- **SQLite in production** - why not: production requires PostgreSQL with PostGIS.
- **Render free services** - why not: free web services sleep after 15 minutes of inactivity, and free Postgres expires after 30 days.

## Consequences

- Easier: managed PostgreSQL supports PostGIS, and Singapore minimizes latency for Masbate users.
- Harder: the paid plans have ongoing cost, and a single region does not provide multi-region failover.
- Revisit when: a measured production requirement needs service or database placement outside Singapore, or the selected web-service plan no longer supports release migrations.
