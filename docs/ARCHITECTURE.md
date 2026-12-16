# Architecture

## API and data flow

The Rails API serves the React client from the same researched SQLite data set.
`GET /api/v1/bundles` is the public, complete offline snapshot: categories,
places with nested access/fare data, islands, stops, and advisories are returned
in one response. It is intentionally not paginated so mobile clients can cache
one consistent browse dataset. It accepts `from`, `island`, and `pax` query
parameters and supports public conditional requests using ETags.

The admin places collection is authenticated and paginated. `page` is a
one-based positive integer, defaulting to 1; `per_page` defaults to 25 and is
clamped to 100. Responses include `meta.page`, `meta.per_page`,
`meta.total_pages`, and `meta.total_count`. Invalid or non-positive values use
the default. Pages are ordered by name and id. Admin clients should follow
`total_pages` to fetch the full collection before local searching.

Implemented routes are bundles index; places index, create, update, and destroy;
and sessions create, show, and destroy. Unimplemented REST actions are not
exposed. The generated OpenAPI document is available at `/api-docs`.

## Security, caching, and deployment

The public bundle route permits wildcard-origin GET requests without credentials.
Session and admin-place requests permit credentials only from the exact
`FRONTEND_ORIGIN`; no wildcard admin CORS is allowed. Rack::Attack limits each
IP to 60 bundle snapshots and 300 places reads per five-minute window. A limit
response is HTTP 429, includes `Retry-After`, and uses
`{ "error": { "code": "rate_limited", "message": "..." } }`.

Bundles are publicly cacheable for five minutes. Admin place pages are private
and cacheable for one minute. Both return ETags. Sentry is configured through
`SENTRY_DSN`, disables default PII, and drops request and user details before
events are sent. Set `FRONTEND_ORIGIN` and `SENTRY_DSN` in the deployment
environment; neither value belongs in source control. Local development seeding
creates an admin only when `DEVELOPMENT_ADMIN_PASSWORD` is supplied, optionally
with `DEVELOPMENT_ADMIN_EMAIL`.

## Masbate transport context

Masbate province is a network of islands, not a single urban transit grid.
Habal-habal are motorcycle rides used where standard roads and scheduled
services do not reach. Tricycles commonly connect terminals and nearby
destinations. Pumpboats are small outrigger boats for local island crossings;
RoRo ferries carry vehicles as well as passengers on larger inter-island routes.
Schedules and fares are research estimates, not live availability.
