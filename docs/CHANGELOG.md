# Changelog

## 2026-10-25, Phase 1

### Added

- Generated OpenAPI 3 documentation from Rswag request specs, with an interactive API reference for implemented API actions. Bundle and place endpoints document their parameters, response and error shapes, and examples. The description gives Masbate context and explains habal-habal, tricycles, pumpboats, and RoRo.
- A stable, complete `GET /api/v1/bundles` snapshot for offline clients, with cache validators and cache headers. The snapshot is not paginated. `GET /api/v1/places` paginates the actual places collection with `page` and `per_page`, default 25 and maximum 100, and returns `meta.page`, `meta.per_page`, `meta.total_pages`, and `meta.total_count`.
- Request protection for public reads: the bundle snapshot allows 60 requests per IP per five minutes, and places reads allow 300. Rate-limit responses use HTTP 429, a `Retry-After` header, and `{ "error": { "code": "...", "message": "..." } }`.

### Changed

- CORS is scoped by API purpose. The public bundle GET is wildcard-origin, GET-only, and credential-free. Sessions and `/api/v1/places` use the exact `FRONTEND_ORIGIN` with credentials. Admin routes do not receive permissive wildcard CORS.
- The API action set matches implemented behavior: bundles expose `index`; places expose `index`, `create`, `update`, and `destroy`. No bundle or place `show`, `new`, or `edit` action is documented as available.

### Security

- Sentry monitoring is configured with `SENTRY_DSN`, with PII collection disabled and request/user secrets scrubbed from reported events. The DSN and frontend deployment origin are environment inputs, not committed values.
- This release does not change the protected CI workflow and does not claim CI automation for Brakeman, bundler-audit, or a full-history Gitleaks scan. The full-history secret scan remains deferred.
