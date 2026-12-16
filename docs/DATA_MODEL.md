# Data model

This reference describes the Rails schema at `backend/db/schema.rb` version `2026_10_25_075729` and associations in `backend/app/models/`. It is for maintainers changing imported data or the API payload. The schema uses SQLite and ordinary decimal latitude/longitude fields, not PostGIS geometry.

## Relationship diagram

```mermaid
erDiagram
    agencies ||--o{ routes : agency_id
    agencies o|--o{ fares : agency_id
    vihicles ||--o{ routes : vihicle_id
    vihicles o|--o{ fare_legs : vihicle_id
    routes ||--o{ trips : route_id
    routes ||--o{ fare_rules : route_id
    fare_legs o|--o{ routes : fare_leg_id
    services ||--o{ trips : service_id
    services ||--o{ service_exceptions : service_id
    trips ||--o{ stop_times : trip_id
    trips ||--o{ frequencies : trip_id
    trips ||--o{ histories : trip_id
    stops ||--o{ stop_times : stop_id
    stops o|--o{ fare_legs : from_stop_id
    stops o|--o{ fare_legs : to_stop_id
    stops o|--o{ places : stop_id
    stops ||--o| stops : parent_stop_id
    stops o|--o| fares : stop_id
    fares ||--o{ fare_rules : fare_id
    fare_legs ||--o{ last_trips : fare_leg_id
    stops ||--o{ last_trips : board_stop_id
    places ||--o{ place_access_legs : place_id
    fare_legs ||--o{ place_access_legs : fare_leg_id
    places ||--o{ place_fees : place_id
    places ||--o{ place_categories : place_id
    categories ||--o{ place_categories : category_id
    places ||--o{ place_vihicles : place_id
    vihicles ||--o{ place_vihicles : vihicle_id
    users ||--o{ histories : user_id
    places ||--o{ images : imageable
    stops ||--o{ images : imageable
```

`o|` marks an optional association. Images use Rails polymorphic ownership, so `imageable_type` and `imageable_id` identify either a place or a stop. The ERD shows model associations; inspect the schema for which links also have database foreign-key constraints. In particular, `histories.user_id` has an index but no database foreign key.

## Data groups

### Destinations and access

- **`places`** stores a destination, its `external_id`, name and description, municipality and island, coordinates and `coord_status`, source, access notes, estimated entrance fee, and prominence fields. `stop_id` is optional and identifies a boarding point, not the destination itself. `prominence_rank`, `prominence_tier`, `source_count`, `prominence_basis`, and `prominence_as_of` describe published coverage, not visit counts.
- **`categories`** and **`place_categories`** classify destinations through a many-to-many join. **`place_vihicles`** records the transport modes associated with a destination.
- **`place_access_legs`** joins a place to ordered `fare_legs`. `option` groups a possible route, and `seq` orders its steps. Different option values are alternatives, not successive parts of one route.
- **`place_fees`** stores entrance, environmental, docking, and other charges, including whether a fee is required. Fee and fare amounts may be ranges or absent.
- **`images`** stores ordered image metadata (`local_path`, `license`, `attribution`, `source_page`, `bytes`, and `caption`) against a place or stop. It also supports uploaded images through Active Storage. Check [`data/ATTRIBUTION.md`](../data/ATTRIBUTION.md) before publishing bundled images.

### Transport schedule

The transit tables follow parts of GTFS Schedule, but the backend is not a one-table-per-file copy of every feed file. GTFS IDs are kept in unique `gtfs_id` columns on agencies, stops, routes, services, and trips, and on fares where provided by the feed.

- **`agencies`**, **`routes`**, and **`vihicles`** describe operators, named services, and mode. Routes require an agency and a mode. A route may reference a `fare_leg` whose timetable it represents. `route_type` uses road `3` or ferry `4`; the mode association distinguishes road services such as tricycles and habal-habal.
- **`stops`** holds boarding places and stations, coordinates, fare zone, island, and terminal detail. Stations may have child stops through `parent_stop_id`. Location and wheelchair boarding values are integer-backed enums.
- **`services`** holds a weekly calendar and validity dates. **`service_exceptions`** adds or removes a service on a particular date.
- **`trips`** belongs to one route and service. **`stop_times`** gives its ordered stops and optional arrival/departure times. **`frequencies`** represents an operating window and headway for frequency-based service. Trips derive their mode through their route; there is no `trips.vihicle_id` column.
- **`fares`** and **`fare_rules`** represent the simpler GTFS fare model: a price and where it applies. These are not the complete source of project fare estimates.

`data/gtfs/shapes.txt` has no corresponding Rails table. The feed includes project-specific columns as well as standard GTFS fields. The import coverage and source-file details live in [`data/gtfs/README.md`](../data/gtfs/README.md).

### Research fares and service notes

- **`fare_legs`** is the project fare and schedule source of truth. It identifies optional origin and destination stops and mode, price range, charging `basis`, `covers_pax`, `fare_kind`, duration, confidence, source and validity date. Its schedule fields distinguish exact `departures`, an operating `window`, `on_demand`, and `unknown`, with separate schedule provenance.
- **`last_trips`** records a last service for one fare leg at one boarding stop. It stores a departure time, whether the return is overnight, confidence, source, and notes. A service window is not itself evidence of a last departure.
- **`advisories`** stores scoped operational information by `external_id`, scope, kind, severity, headline, detail, optional season, confidence, source, and date. Seasonal boundaries are month-day strings. The client can evaluate them offline.
- **`islands`** stores island names and descriptions. It currently has no declared Active Record associations.

A fare or fee `basis` differentiates per-person prices from a cost shared per boat or vehicle. Shared amounts are split across whole units according to `covers_pax`, then divided by party size. `fare_kind` distinguishes fixed tickets, ranges, negotiated prices, and hires. Confidence values are `published`, `reported`, `estimate`, `stale`, and `unknown`; they describe provenance, not statistical probabilities.

## Domain terms

- **Habal-habal** is a motorcycle ride hired locally, usually negotiated rather than run on a fixed timetable.
- **Tricycle** is a local motorized three-wheel road vehicle. GTFS has no separate route type for it, so it uses road route type `3` and the project mode association distinguishes it.
- **Pumpboat** is a local powered boat used for island crossings. It may have an operating window or reported departures; do not treat a window as a published timetable.
- **RoRo** means roll-on/roll-off ferry service that carries vehicles as well as passengers. The project represents it as a ferry mode and route type `4`.

## Model and schema details

- Most imported records are keyed to external/GTFS identifiers, while Rails primary keys connect associations. Rails timestamps vary by table; they are not universal schema columns.
- `Trip#departure`, `Trip#arrival`, and `Trip#duration_minutes` derive from its first and last ordered `stop_times`. They can be `nil` until those times are present.
- `FareLeg` computes party-size fare ranges, identifies cross-island legs from stop islands, and can resolve a last departure from a collected `last_trips` row or a sufficiently trustworthy schedule. It does not query PostGIS.
- `User#commuter_type` has integer-backed `local`, `traveller`, and `admin` values. `History` belongs to both a user and a trip, and gets its mode through `trip -> route -> vihicle`.
- The spelling `vihicle` is the existing model, table, and foreign-key spelling. Keep it consistent in schema and Rails associations unless a separately scoped migration renames it.

For the source CSV and GTFS field-level collection rules, see [`data/README.md`](../data/README.md) and [`data/gtfs/README.md`](../data/gtfs/README.md). For collection and verification practice, see [`SURVEY_METHODOLOGY.md`](SURVEY_METHODOLOGY.md).
