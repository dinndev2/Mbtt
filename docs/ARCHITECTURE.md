# Architecture

## Offline data flow

The web client uses one versioned snapshot of the public reference data. On first launch, it downloads the complete snapshot, decodes it, and saves the data and content version locally before rendering from that copy. The snapshot uses the API's serializers and deterministic ordering, and contains categories, places, islands, stops, advisories, all vehicle types in the top-level `vihicles` collection, and `meta`. Place vehicle types, terminal stops, fare estimates and their routes, schedules and fare details remain nested in the existing `PlaceSerializer` shapes; there are no standalone route or fare collections. It excludes places with prominence tier `Place::UNVERIFIED_TIER` and photos marked unverified. It is a shared dataset, not a user-specific or query-filtered bundle.

When online, the client polls the version endpoint, which returns the snapshot's current content version and `generated_at` timestamp. If the returned content hash matches the locally stored version, it keeps using the saved snapshot. If the hash differs, it downloads the snapshot, decodes it completely, then atomically replaces the saved data and version together. Keep the previous snapshot available until that replacement succeeds. The snapshot and version endpoint expose the same content version. A matching ETag on a snapshot request returns `304 Not Modified` with no body, so clients can revalidate without downloading unchanged data. Snapshot responses support gzip compression when requested and vary on `Accept-Encoding`. `generated_at` is informational metadata, not part of the content hash: a timestamp-only change must not invalidate an otherwise unchanged snapshot.

When offline, the client reads the last successfully saved snapshot and does not require an API request to browse it. If the first download has not completed, no local snapshot is available yet. Keep the previous snapshot available until a refreshed response is fully downloaded and decoded; an interrupted refresh must not replace the usable copy.

Snapshot JSON contains image URLs or local paths, not image bytes. Cache photo files separately from snapshot JSON, keyed by the complete URL, and reuse cached files while that URL remains in the snapshot. Bundled image paths are stable asset paths; uploaded images use Active Storage blob URLs (`ImageSerializer`), whose host depends on the API request's URL options. Do not assume uploaded-image URLs are host-independent or cache by blob identity alone. Replace a cached photo when its URL changes or disappears from a refreshed snapshot. The API currently supplies original image URLs, not thumbnail variants. Refreshing the JSON does not itself download or refresh photo files.

## Snapshot payload size

### Local snapshot response body

| Encoding | Response-body bytes |
| --- | ---: |
| Uncompressed JSON | Unavailable |
| Gzip | Unavailable |

Both body sizes must be measured from the same seeded database, using the seed inputs in `backend/db/seeds.rb` and `data/`, excluding HTTP headers. No numeric measurement is available from the reviewed run. The earlier Rails boot attempt was blocked by missing locked gems: Bundler reported `Bundler::GemNotFound` for Rails 8.0.5.1, SQLite 3.2.9.6 and other gems. Do not treat missing measurements as zero or substitute estimates.

## API and application

The Rails API serializes the shared data for clients. `backend/app/controllers/api/v1/bundles_controller.rb` serves the parameterized browse bundle, while the snapshot contract above serves a stable offline copy. Existing serializers define the JSON shapes; image serialization returns references rather than image data.

The React and TypeScript application consumes the API and presents places, routes, fares and terminal information. Its local snapshot is the fallback for poor or absent network access; fares and schedules remain researched data and should be confirmed with operators before travel.
