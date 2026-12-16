# ADR 0002: Render hosting

## Status

Accepted for deployment configuration. No service or database has been provisioned.

## Context

MBTT serves travellers and locals on Masbate Island, so keeping the application and its database in Singapore reduces distance to users. Production requires PostgreSQL with PostGIS support. HTTPS, database-backed health checks, and repeatable releases are also required.

## Decision

Use Render for the Rails web service and managed PostgreSQL, in the Singapore region. Render supports PostGIS on PostgreSQL 13 and later; enable it on the database with `CREATE EXTENSION IF NOT EXISTS postgis;` before deploying spatial features.

## Consequences

Render's free web services can sleep while idle and take time to wake. Render's free PostgreSQL hosting lasts 30 days, after which an upgrade is required for continued hosting. Do not treat the free database as a permanent production option; confirm account-specific costs before choosing a paid plan. No paid resource is selected or provisioned by this decision.

The hosting review did not provide a public deployment URL or account-specific cost evidence in this checkout. Record the URL only after deployment and verification; do not infer pricing for a particular account.
