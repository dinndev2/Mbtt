# 0002 - Production hosting uses Render in Singapore

Status: proposed

## Context

The service is for travellers in Masbate, Ticao and Burias, so a regional production location is preferable to a distant US or European region. Render lists Singapore as an available region. Render supports PostGIS on PostgreSQL 13 and later; the extension can be enabled with `CREATE EXTENSION`. No account-specific pricing or deployed service has been verified, and no production URL is known.

## Decision

Use Render as the production hosting target, with the web service and PostgreSQL database in Singapore. Keep the database plan unselected until an owner evaluates the required durability and current account pricing. Treat PostGIS as supported when spatial features need it, not as an assumption that it is already enabled.

## Alternatives considered

- **Use a Render region outside Southeast Asia**: why not: a more distant region offers no demonstrated benefit for Masbate users; measure actual latency before reconsidering.
- **Host on another provider or a self-managed VPS**: why not: it adds a separate operational model without a verified requirement Render cannot meet.

## Consequences

- Easier: the application and database share a hosting platform and regional placement, and PostgreSQL can enable PostGIS when needed.
- Harder: Render's free PostgreSQL hosting lasts 30 days and then requires an upgrade; its free web services can sleep, so requests may incur cold starts. No paid database tier or price is selected here.
- Revisit when: production requires a durable database beyond the free 30-day period, or measured Singapore-region latency fails the service's documented response-time target.
