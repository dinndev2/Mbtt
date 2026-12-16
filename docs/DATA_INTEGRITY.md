# Data integrity checks

Run the read-only report from the Rails application directory:

```sh
cd backend
bin/rails data:check
```

The task prints findings grouped under **Errors** and **Warnings**, with each finding's check name, survey action, affected record label, and database ID. It then lists checks that are deferred and not run. A finding is a worklist item, not an automatic correction: the report does not block application use, change records, or establish that a record is definitely wrong. Confirm the source with a field survey or the credited source before changing data.

The same findings are exposed to the admin dashboard through the data-integrity API. The API includes the deferred-check explanations; access is limited to authenticated admins.

## Implemented checks

A check appears only when it has affected records. Missing dates count as stale. Freshness defaults to **730 days**: a date earlier than `Date.current - 730 days` is stale; a date exactly on the cutoff is not. Set `DATA_INTEGRITY_FRESHNESS_DAYS` in the backend environment to a different non-negative integer day count. The threshold is an operational reminder to re-confirm volatile information, not a claim that the underlying value became false on that date.

| Check | Severity | What is reported and why | Action |
| --- | --- | --- | --- |
| `place_name_missing` | Error | Places with a blank name. | Supply the locally used name and confirm it with a municipal tourism office or field survey. |
| `place_coordinates_missing` | Warning | Places missing either latitude or longitude. | Add or verify coordinates using a field survey or credited local source. |
| `place_island_missing` | Warning | Places with no island value. | Confirm the island with the municipal tourism office and record it. |
| `fare_leg_price_missing` | Warning | Fare legs with no minimum fare amount (`amount_min_php`). This indicates a missing amount, not a missing regular or discounted passenger category. | Ask the operator or ticket counter for the current fare and record amount, basis, source, and as-of date. |
| `route_fare_missing` | Warning | Routes with no applicable fare through FareRule. This includes linked route rules and matching route-less, zone-based rules; passenger classes are not inferred. | Confirm whether a passenger fare exists; add an applicable fare rule or document that travel is free. |
| `place_photo_missing` | Warning | Publicly exposed places without a linked Image record. Every Place is checked because the public bundle serves `Place.all`. | Add a credited, permitted representative photo, or record why none is available. |
| `terminal_photo_missing` | Warning | Stops with role `terminal` or `gateway`, plus GTFS station Stops, without a linked Image record. Stops with roles `jump_off` or `landing` are not eligible unless they are GTFS stations. | Add a credited photo of the terminal entrance or boarding area, or document why none is available. |
| `place_access_missing` | Warning | Publicly exposed places with no PlaceAccessLeg. | Identify a practical access route and link a surveyed FareLeg, or document that no public route is available. |
| `masbate_coordinate_outside_bounds` | Warning or error | Places whose island is Masbate and which have both coordinates, but fall outside the inclusive latitude **11.7–12.6 N** and longitude **123.1–124.2 E** box. An outside point is a warning; when swapping latitude and longitude puts it inside the box, it is an error for likely swapped coordinates. | Verify the point against a credited map or field survey. For the error, confirm coordinate order against the original source. The box applies only to Masbate-island records, not Ticao or Burias. |
| `fare_price_freshness` | Warning | Priced FareLeg records whose `valid_as_of` date is missing or older than the configured cutoff. | Reconfirm with the operator or ticket counter and record the observation date. |
| `fare_schedule_freshness` | Warning | Fare legs with a known `schedule_kind` other than `unknown` whose `schedule_as_of` date is missing or older than the cutoff. | Reconfirm operating days and times with the operator or terminal; record the source and date. |
| `place_fee_freshness` | Warning | PlaceFee records whose `valid_as_of` date is missing or older than the cutoff. | Confirm the fee and whether it is required with the place or local tourism office, then record the date. |
| `stop_detail_freshness` | Warning | Stops with at least one of `role`, `port_authority`, `navigation`, `serves`, `operators`, `facilities`, or `ticketing` populated, whose `detail_as_of` date is missing or older than the cutoff. | Reconfirm terminal details with the port authority or terminal; record the source and date. |
| `place_prominence_freshness` | Warning | Places with a prominence rank or tier whose `prominence_as_of` date is missing or older than the cutoff. | Recheck the prominence sources and record the latest review date. |
| `route_schedule_freshness` | Warning | Routes with a known schedule confidence whose `schedule_as_of` date is missing or older than the cutoff. | Confirm the route schedule with the operator or terminal and record its source and date. |
| `advisory_freshness` | Warning | Advisory records whose `valid_as_of` date is missing or older than the cutoff. | Reconfirm with the named source and record the verification date. |
| `last_trip_freshness` | Warning | LastTrip records whose `valid_as_of` date is missing or older than the cutoff. | Confirm the last departure with the operator or terminal and record the verification date. |
| `place_stop_island_mismatch` | Warning | A place linked to a boarding stop where both island values are present but differ after trimming whitespace and ignoring case. | Check that the linked stop serves the place and is on the same island; correct the place or stop reference if needed. |
| `image_reference_missing` | Error | Image records whose polymorphic `imageable_type` and ID do not resolve to a Place or Stop. | Restore the missing target or remove the image row if its target was deleted. |
| `history_user_missing` | Error | History records with a user ID that does not resolve to a User. | Restore the missing account or remove the history row if the account was deleted. |
| `advisory_subject_missing` | Error | Place-, route-, or leg-scoped advisories whose natural-key `scope_ref` does not resolve. Province, island and municipality advisories have no subject reference. | Correct the scope reference to an existing stable identifier or remove the stale advisory. |

The coordinate box is a screening bound for Masbate-island places, not a coastline or site-accuracy validator. The source data includes Ticao and Burias records outside that box, so applying it across all islands would create false findings. Place coordinates can also be town centroids rather than surveyed attraction points.

## Deferred checks

These checks are intentionally **not implemented** and are listed separately in the CLI/API response. Their absence is a limit of the current schema or source data, not a clean result.

| Deferred check | Why it cannot be grounded in current data |
| --- | --- |
| `coastline_in_water` | Place coordinates are points, but there is no coastline or water-polygon dataset to test whether a point lies in water. |
| `landmark_designation` | There is no imported route-shape geometry or explicit route-landmark designation; straight-line points cannot establish landmark absence or road distance. |
| `route_landmark_mapping` | Routes do not identify landmark Places and no route-shape geometry is stored, so missing route-to-landmark mappings cannot be inferred. |
| `stop_hours_completeness` | Stop has no facility opening-hours field. FareLeg schedules and GTFS `stop_times` describe route service or departures, not when a terminal or its facilities are open, so route schedules cannot establish facility hours. |
| `distance_vehicle_plausibility` | Routes and FareLegs have no reliable distance or vehicle-capacity data. |
| `distance_duration_plausibility` | Reliable route distances are not paired with surveyed end-to-end durations. |
| `distance_normalized_fare_outliers` | There is no reliable route-shape distance for normalizing fares by distance. |
| `passenger_class_fare_coverage` | Fare and FareLeg have no passenger-class field, so regular and discounted coverage or price ratios cannot be distinguished. |
| `publication_state_references` | Place has no publication flag, and the public bundle currently exposes `Place.all`; there is no distinct published set to compare with. |
| `undated_gtfs_fare_freshness` | Imported GTFS Fare records have no source observation date, so they cannot be checked for age. |

The schema and current code can evolve. Revisit these deferrals only when the missing source data or explicit model fields become available; do not infer them from straight-line coordinates, fare amounts, or the current public Place set.
