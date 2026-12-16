# Survey methodology

This guide is for the person collecting or revising Masbate travel data. It separates documented claims from estimates so travellers can see what is known, what is uncertain, and when a value needs checking.

## Current evidence base

The current dataset is desk research, not a completed field survey. Sources recorded in [`data/`](../data/) include ferry and operator listings, MARINA route and rate records, LGU rate sheets and tourism pages, travel writing, and other published references. The research README records an initial collection date of 20 August 2026; individual records may have later `valid_as_of`, `schedule_as_of`, or `prominence_as_of` dates. Check each row rather than treating the initial date as the date of every claim.

The working files separate claims that age at different rates:

- [`fare_legs.csv`](../data/fare_legs.csv) records fares, fare basis, fare type, duration, and separate schedule details and sources.
- [`last_trips.csv`](../data/last_trips.csv) records a last service at a particular boarding stop. It is not inferred from an operating window.
- [`place_access.csv`](../data/place_access.csv) records alternative access routes and their ordered legs; [`place_fees.csv`](../data/place_fees.csv) records required and optional destination charges.
- [`places.csv`](../data/places.csv) records destination descriptions, coordinates and precision status, source notes, and the published-coverage prominence measure.
- [`stops.csv`](../data/stops.csv), [`advisories.csv`](../data/advisories.csv), and [`gtfs/`](../data/gtfs/) hold terminal details, offline operational guidance, and the transit schedule model.

## Sources and collection

1. Prefer a primary source for a claim: the operator for current departures and prices, a regulator such as MARINA for authorized route or rate information, and the relevant LGU for local fees or destination access.
2. Use recent independent listings and first-hand travel writing as reported evidence when a primary source is unavailable. Record the exact page or document URL, the date it applies to, and a note that describes what it supports.
3. Keep source claims separate when they conflict. Record ranges where sources give a real range, and explain unresolved differences in `notes`; do not silently average or choose the most convenient value.
4. Record departure schedules separately from fares. An operator may change one without changing the other. Put a schedule date and source in the schedule provenance fields, not only in the fare provenance.
5. Do not infer a last departure from the closing time of a load-and-go service. Ask about the last actual departure or when vehicles stop being available. [`data/ASK-TOURISM.md`](../data/ASK-TOURISM.md) groups unanswered last-service questions by how many destinations an answer would unblock.

## Field verification procedure

When on-island collection becomes available, use this sequence for each route or destination:

1. Ask the operator, terminal dispatcher, driver association, port authority, or destination manager the question that matches the service. For a ferry, ask the last departure from each end and the days it runs. For habal-habal or tricycles, ask when a ride can still be found, since there may be no scheduled last trip.
2. Record the name or role of the source, the place and direction, the date and local time, the exact answer, the fare basis and passenger/vehicle capacity, and whether the answer is a posted rate, an observed charge, or an estimate from the source.
3. Confirm the return separately. A timetable in one direction does not establish the other direction. Record whether a return is the same day or the following day.
4. Check boarding points, transfer points, and destination coordinates on the ground where safe. Save coordinates in decimal degrees and record how they were obtained. Use `verified` only for a location checked with an authoritative or directly confirmed location, not for a town-centre proxy or copied web pin.
5. Ask about seasonal, tide, weather, daylight-navigation, cash, permit, and access restrictions that could make an otherwise valid route unusable. Record durable guidance as an advisory; do not encode a claim about live conditions as offline truth.
6. Compare the result against existing sources and a second independent source when available. Resolve a conflict only when evidence supports the decision; otherwise retain the range or mark the uncertainty.

The current project README states that no ground survey has yet been carried out. Field verification above is a collection procedure, not a claim that these steps have already been completed.

## Confidence, estimation, and uncertainty

The fare and schedule confidence vocabulary is `published`, `reported`, `estimate`, `stale`, and `unknown`:

| Value | Use |
| --- | --- |
| `published` | A primary authority or operator source publishes the claim. Record the document or page and its effective date. |
| `reported` | A dated secondary source reports the claim, ideally corroborated independently. It is not an operator-verified current fact. |
| `estimate` | A value is inferred from a comparable route or plausible operating pattern. Explain the inference in `notes`; do not present an invented headway as a fixed departure. |
| `stale` | The evidence is real but old enough that the value may have changed. Preserve its source date and state the concern. |
| `unknown` | No usable evidence was found. Leave amount or schedule fields empty rather than fabricate a value. |

Confidence is a provenance label, not a probability. Preserve `amount_min_php` and `amount_max_php` for a quoted range. Use `basis` and `covers_pax` to represent whether the amount is per person or shared by a vehicle or boat. An unpriced leg stays unpriced. An uncertain coordinate remains marked `town_centroid` or `web_sourced`; only field or authoritative verification justifies changing that status. Prominence records independent published coverage, not popularity or visitor volume.

## Updating records

Edit the relevant source CSV or GTFS file, keep its header and identifier conventions, and update provenance fields whenever the supporting evidence changes. Keep separate fare and schedule dates. Preserve disputed values and their explanations instead of overwriting the history in prose. Check related access chains, last-trip entries, stop references, advisories, and API-facing IDs when a route or location changes.

The data README describes the CSVs, their semantics, and the database seed workflow. After changing data, use the documented seed workflow from `backend/` (`bin/rails db:seed`) so the local database reflects the source files. Validate GTFS according to [`data/gtfs/README.md`](../data/gtfs/README.md). Before publishing photos, check the license and attribution requirements in [`data/ATTRIBUTION.md`](../data/ATTRIBUTION.md).
