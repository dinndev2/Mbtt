class DataIntegrityCheck
  FRESHNESS_DAYS = 730
  MASBATE_BOUNDS = { latitude: 11.7..12.6, longitude: 123.1..124.2 }.freeze

  # These checks need geometry or data distinctions that the current schema does not carry.
  DEFERRED_CHECKS = [
    {
      check: "coastline_in_water",
      reason: "Place coordinates are points, and the repository has no coastline or water polygon data to validate them against."
    },
    {
      check: "landmark_designation",
      reason: "There is no imported route-shape geometry or explicit route-landmark designation; straight-line points cannot establish landmark absence or road distance."
    },
    {
      check: "distance_vehicle_plausibility",
      reason: "Route and FareLeg records do not store reliable route distances or vehicle capacities, so distance-to-vehicle plausibility cannot be calculated."
    },
    {
      check: "distance_duration_plausibility",
      reason: "The database does not carry reliable route distances alongside surveyed end-to-end durations, so distance-to-duration plausibility cannot be calculated."
    },
    {
      check: "distance_normalized_fare_outliers",
      reason: "There is no reliable route-shape distance, so fares cannot be normalized by distance and compared meaningfully."
    },
    {
      check: "passenger_class_fare_coverage",
      reason: "Fare and FareLeg have no passenger-class field, so regular and discounted coverage or their price ratios cannot be distinguished."
    },
    {
      check: "undated_gtfs_fare_freshness",
      reason: "Imported GTFS Fare rows have no source observation date; only records with an available source date can be checked for freshness."
    },
    {
      check: "publication_state_references",
      reason: "Place has no publication flag, and the public bundle currently exposes Place.all, so there is no separate published set to compare."
    },
    {
      check: "stop_hours_completeness",
      reason: "Stop has no hours field. Operating information is represented by FareLeg schedule columns and GTFS stop_times, so a Stop-level hours check would misstate the schema."
    },
    {
      check: "route_landmark_mapping",
      reason: "Routes do not identify landmark Places and no route-shape geometry is stored, so missing route-to-landmark mappings cannot be inferred."
    }
  ].freeze

  def findings
    completeness + masbate_coordinates + freshness + referential_integrity
  end

  def completeness
    [missing_place_names, missing_place_coordinates, missing_place_islands, missing_route_fares,
     missing_place_photos, missing_terminal_photos, places_without_access_legs,
     missing_fare_leg_prices].compact
  end

  def missing_place_names
    finding("place_name_missing", "error", Place.all.to_a.select { |place| place.name.blank? },
            "Supply the place's locally used name and confirm it with a municipal tourism office or a field survey.")
  end

  def missing_place_coordinates
    finding("place_coordinates_missing", "warning",
            Place.all.to_a.select { |place| place.latitude.nil? || place.longitude.nil? },
            "Add or verify the place coordinates using a field survey or a credited local source.")
  end

  def missing_place_islands
    finding("place_island_missing", "warning", Place.all.to_a.select { |place| place.island.blank? },
            "Confirm which island contains the place with its municipal tourism office, then record the island.")
  end

  def missing_fare_leg_prices
    finding("fare_leg_price_missing", "warning", FareLeg.where(amount_min_php: nil).to_a,
            "Ask the operator or ticket counter for the current fare and record its amount, basis, source, and as-of date.")
  end

  def masbate_coordinates
    candidates = Place.where("LOWER(island) = ?", "masbate")
                      .where.not(latitude: nil).where.not(longitude: nil).to_a
    outside = candidates.reject { |place| inside_masbate_bounds?(place.latitude, place.longitude) }
    swapped, other_outside = outside.partition do |place|
      inside_masbate_bounds?(place.longitude, place.latitude)
    end

    [
      finding(
        "masbate_coordinate_outside_bounds", "warning", other_outside,
        "Verify this Masbate-island coordinate against a credited map or field survey; do not apply this bounding box to Ticao or Burias."
      ),
      finding(
        "masbate_coordinate_outside_bounds", "error", swapped,
        "Latitude and longitude appear swapped: confirm their order against the original source or a field survey."
      )
    ].compact
  end

  def missing_route_fares
    direct_route_ids = FareRule.where.not(route_id: nil).pluck(:route_id).to_h { |id| [id, true] }
    route_data = Route.includes(trips: { stop_times: :stop }).map do |route|
      trip_zones = route.trips.map do |trip|
        trip.stop_times.map { |stop_time| stop_time.stop&.zone_id }
      end
      [route, trip_zones]
    end
    zone_rules = FareRule.where(route_id: nil).to_a
    globally_covered = zone_rules.any? do |rule|
      rule.origin_zone.blank? && rule.destination_zone.blank? && rule.contains_zone.blank?
    end
    routes = route_data.filter_map do |route, trip_zones|
      next if direct_route_ids[route.id] || globally_covered

      covered_by_zone_rule = zone_rules.any? do |rule|
        trip_zones.any? { |zones| route_trip_matches_fare_rule?(zones, rule) }
      end
      route unless covered_by_zone_rule
    end
    finding(
      "route_fare_missing", "warning", routes,
      "Confirm whether this route has a passenger fare; add a route fare rule from the operator or ticket counter, or document that it is free."
    )
  end

  def missing_place_photos
    photographed_ids = Image.where(imageable_type: "Place").distinct.pluck(:imageable_id)
    places = Place.where.not(id: photographed_ids).to_a
    finding(
      "place_photo_missing", "warning", places,
      "Add a credited, representative place photo with permission, or record why no suitable image is available."
    )
  end

  def missing_terminal_photos
    photographed_ids = Image.where(imageable_type: "Stop").distinct.pluck(:imageable_id)
    terminals = Stop.where(location_type: :station).or(Stop.where(role: %w[terminal gateway]))
                    .where.not(id: photographed_ids).to_a
    finding(
      "terminal_photo_missing", "warning", terminals,
      "Add a credited photo of the terminal entrance or boarding area with permission, or record why no suitable image is available."
    )
  end

  def places_without_access_legs
    places = Place.left_outer_joins(:place_access_legs).where(place_access_legs: { id: nil }).to_a
    finding(
      "place_access_missing", "warning", places,
      "Identify a practical way to reach this public place and link a surveyed FareLeg, or document that no public access route is available."
    )
  end

  def freshness
    [stale_fare_prices, stale_fare_schedules, stale_place_fees, stale_stop_details,
     stale_place_prominence, stale_route_schedules, stale_advisories, stale_last_trips].compact
  end

  def stale_fare_prices
    stale_finding("fare_price_freshness", FareLeg.where.not(amount_min_php: nil).to_a, :valid_as_of,
                  freshness_cutoff,
                  "Confirm the fare with the operator or ticket counter and record the date of the new observation.")
  end

  def stale_fare_schedules
    stale_finding("fare_schedule_freshness", FareLeg.where.not(schedule_kind: "unknown").to_a,
                  :schedule_as_of, freshness_cutoff,
                  "Confirm operating days and times with the operator or terminal, then record the schedule source and as-of date.")
  end

  def stale_place_fees
    stale_finding("place_fee_freshness", PlaceFee.all.to_a, :valid_as_of, freshness_cutoff,
                  "Confirm the fee and its required or optional status with the place or local tourism office, then record the as-of date.")
  end

  def stale_stop_details
    stop_details = Stop.all.to_a.select do |stop|
      %w[role port_authority navigation serves operators facilities ticketing].any? do |attribute|
        stop.public_send(attribute).present?
      end
    end
    stale_finding("stop_detail_freshness", stop_details, :detail_as_of, freshness_cutoff,
                  "Reconfirm these terminal details with the port authority or terminal and record the source and as-of date.")
  end

  def stale_place_prominence
    prominence_records = Place.all.to_a.select do |place|
      place.prominence_rank.present? || place.prominence_tier.present?
    end
    stale_finding("place_prominence_freshness", prominence_records, :prominence_as_of, freshness_cutoff,
                  "Recheck the prominence sources and record the date of the latest source review.")
  end

  def stale_route_schedules
    route_schedules = Route.where.not(schedule_confidence: [nil, "unknown"]).to_a
    stale_finding("route_schedule_freshness", route_schedules, :schedule_as_of, freshness_cutoff,
                  "Confirm this route's operating schedule with the operator or terminal, then record the schedule source and as-of date.")
  end

  def stale_advisories
    stale_finding("advisory_freshness", Advisory.all.to_a, :valid_as_of, freshness_cutoff,
                  "Reconfirm this advisory with its named source and record the date it was last verified.")
  end

  def stale_last_trips
    stale_finding("last_trip_freshness", LastTrip.all.to_a, :valid_as_of, freshness_cutoff,
                  "Confirm the last departure with the operator or terminal and record the date it was last verified.")
  end

  def referential_integrity
    [place_stop_island_mismatches, orphaned_image_references,
     orphaned_history_references, orphaned_advisory_references].compact
  end

  def place_stop_island_mismatches
    mismatches = Place.includes(:stop).to_a.select do |place|
      place.stop && place.island.present? && place.stop.island.present? &&
        !place.island.strip.casecmp?(place.stop.island.strip)
    end
    finding("place_stop_island_mismatch", "warning", mismatches,
            "Check that the linked boarding stop serves this place and is on the same island; correct the stop or place reference if needed.")
  end

  def orphaned_image_references
    images = Image.all.to_a
    place_ids = images.select { |image| image.imageable_type == "Place" }.map(&:imageable_id).compact.uniq
    stop_ids = images.select { |image| image.imageable_type == "Stop" }.map(&:imageable_id).compact.uniq
    existing_place_ids = Place.where(id: place_ids).pluck(:id).to_h { |id| [id, true] }
    existing_stop_ids = Stop.where(id: stop_ids).pluck(:id).to_h { |id| [id, true] }
    orphans = images.reject do |image|
      case image.imageable_type
      when "Place" then existing_place_ids[image.imageable_id]
      when "Stop" then existing_stop_ids[image.imageable_id]
      else false
      end
    end
    finding(
      "image_reference_missing", "error", orphans,
      "Restore the missing imageable Place or Stop, or remove this image record if its target was deleted."
    )
  end

  def orphaned_history_references
    histories = History.all.to_a
    user_ids = histories.map(&:user_id).compact.uniq
    existing_user_ids = User.where(id: user_ids).pluck(:id).to_h { |id| [id, true] }
    orphans = histories.reject { |history| history.user_id.present? && existing_user_ids[history.user_id] }
    finding(
      "history_user_missing", "error", orphans,
      "Restore the missing user account or remove this history row if its account was deleted."
    )
  end

  def orphaned_advisory_references
    advisories = Advisory.where(scope: %w[place route leg]).to_a
    places = Place.pluck(:external_id).to_h { |id| [id, true] }
    routes = Route.pluck(:gtfs_id).to_h { |id| [id, true] }
    legs = FareLeg.pluck(:external_id).to_h { |id| [id, true] }
    orphans = advisories.reject do |advisory|
      case advisory.scope
      when "place" then places[advisory.scope_ref]
      when "route" then routes[advisory.scope_ref]
      when "leg" then legs[advisory.scope_ref]
      end
    end
    finding(
      "advisory_subject_missing", "error", orphans,
      "Link this advisory to an existing place, route, or fare leg using that subject's stable identifier, or correct its scope reference."
    )
  end

  private

  def freshness_cutoff
    days = Integer(ENV.fetch("DATA_INTEGRITY_FRESHNESS_DAYS", FRESHNESS_DAYS.to_s), 10)
    raise ArgumentError, "DATA_INTEGRITY_FRESHNESS_DAYS must be non-negative" if days.negative?

    Date.current - days.days
  end

  def inside_masbate_bounds?(latitude, longitude)
    MASBATE_BOUNDS[:latitude].cover?(latitude.to_f) && MASBATE_BOUNDS[:longitude].cover?(longitude.to_f)
  end

  def route_trip_matches_fare_rule?(zones, rule)
    endpoints_match = if rule.origin_zone.present? || rule.destination_zone.present?
                        origin_matches = rule.origin_zone.blank? || zones.first == rule.origin_zone
                        destination_matches = rule.destination_zone.blank? || zones.last == rule.destination_zone
                        origin_matches && destination_matches
                      else
                        true
                      end
    contains_matches = rule.contains_zone.blank? || zones.include?(rule.contains_zone)

    endpoints_match && contains_matches
  end

  def stale_finding(check, records, date_attribute, cutoff, description)
    affected = records.select do |record|
      as_of = record.public_send(date_attribute)
      as_of.nil? || as_of < cutoff
    end
    finding(check, "warning", affected, description)
  end

  def finding(check, severity, records, description)
    return if records.empty?

    {
      check: check,
      severity: severity,
      records: records.map { |record| { id: record.id, label: record_label(record) } },
      description: description
    }
  end

  def record_label(record)
    label = case record
            when Place then record.name.presence || "Place ##{record.id}"
            when Route then "#{record.name.presence || "Route ##{record.id}"} (#{record.gtfs_id})"
            when FareLeg then "Fare leg #{record.external_id.presence || record.id}"
            when PlaceFee then "Place fee #{record.external_id.presence || record.id}"
            when Stop then record.name.presence || "Stop ##{record.id}"
            else "#{record.class.name} ##{record.id}"
            end
    external_id = record.try(:external_id)
    external_id.present? && !label.include?(external_id) ? "#{label} (#{external_id})" : label
  end
end
