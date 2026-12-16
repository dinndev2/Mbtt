require "test_helper"

class DataIntegrityCheckTest < ActiveSupport::TestCase
  test "reports routes without fares and accepts direct and applicable zone fares" do
    no_fare = integrity_route("T_NO_FARE")
    with_fare = integrity_route("T_WITH_FARE")
    with_zone_fare = integrity_route("T_WITH_ZONE_FARE")
    with_contains_fare = integrity_route("T_WITH_CONTAINS_FARE")
    unrelated_zone = integrity_route("T_UNRELATED_ZONE")
    direct_fare = Fare.create!(gtfs_id: "T_ROUTE_FARE", price: 25)
    zone_fare = Fare.create!(gtfs_id: "T_ZONE_FARE", price: 30)
    contains_fare = Fare.create!(gtfs_id: "T_CONTAINS_FARE", price: 35)
    FareRule.create!(route: with_fare, fare: direct_fare)
    FareRule.create!(fare: zone_fare, origin_zone: "ORIGIN", destination_zone: "DESTINATION")
    FareRule.create!(fare: contains_fare, contains_zone: "MIDDLE")
    create_trip_with_zones(with_zone_fare, %w[ORIGIN DESTINATION])
    create_trip_with_zones(with_contains_fare, %w[ORIGIN MIDDLE DESTINATION])
    create_trip_with_zones(unrelated_zone, %w[OTHER OTHER_END])

    finding = DataIntegrityCheck.new.missing_route_fares

    assert_equal [no_fare.id, unrelated_zone.id].sort, finding[:records].map { |record| record[:id] }.sort
    assert_equal "warning", finding[:severity]
    assert_empty finding[:records].select { |record| record[:id] == with_fare.id }
    assert_empty finding[:records].select { |record| record[:id] == with_zone_fare.id }
    assert_empty finding[:records].select { |record| record[:id] == with_contains_fare.id }
    assert_includes finding[:records], { id: no_fare.id, label: "Route T_NO_FARE (T_NO_FARE)" }
  end

  test "reports stations and role-based terminals without photos, excluding other roles and photos" do
    place_without_photo = Place.create!(name: "Photo gap", external_id: "T_NO_PHOTO")
    place_with_photo = Place.create!(name: "Photo covered", external_id: "T_HAS_PHOTO")
    terminal_without_photo = Stop.create!(gtfs_id: "T_NO_TERMINAL_PHOTO", name: "Photo-less terminal",
                                          location_type: :station)
    terminal_with_photo = Stop.create!(gtfs_id: "T_HAS_TERMINAL_PHOTO", name: "Terminal with photo",
                                        role: "terminal")
    gateway_without_photo = Stop.create!(gtfs_id: "T_NO_GATEWAY_PHOTO", name: "Photo-less gateway",
                                         role: "gateway")
    gateway_with_photo = Stop.create!(gtfs_id: "T_HAS_GATEWAY_PHOTO", name: "Gateway with photo",
                                      role: "gateway")
    jump_off = Stop.create!(gtfs_id: "T_JUMP_OFF", name: "Jump off", role: "jump_off")
    landing = Stop.create!(gtfs_id: "T_LANDING", name: "Landing", role: "landing")
    unrelated = Stop.create!(gtfs_id: "T_UNRELATED_ROLE", name: "Boarding", role: "boarding")
    Image.create!(imageable: place_with_photo, seq: 1, local_path: "/places/covered.jpg", license: "CC BY-SA")
    [terminal_with_photo, gateway_with_photo].each do |stop|
      Image.create!(imageable: stop, seq: 1, local_path: "/stops/#{stop.gtfs_id}.jpg", license: "CC BY-SA")
    end
    checker = DataIntegrityCheck.new

    place_finding = checker.missing_place_photos
    terminal_finding = checker.missing_terminal_photos

    assert_includes place_finding[:records].map { |record| record[:id] }, place_without_photo.id
    refute_includes place_finding[:records].map { |record| record[:id] }, place_with_photo.id
    assert_includes terminal_finding[:records].map { |record| record[:id] }, terminal_without_photo.id
    refute_includes terminal_finding[:records].map { |record| record[:id] }, terminal_with_photo.id
    assert_includes terminal_finding[:records].map { |record| record[:id] }, gateway_without_photo.id
    refute_includes terminal_finding[:records].map { |record| record[:id] }, gateway_with_photo.id
    [jump_off, landing, unrelated].each do |stop|
      refute_includes terminal_finding[:records].map { |record| record[:id] }, stop.id
    end
  end

  test "reports public places without an access leg and accepts places with one" do
    unreachable = Place.create!(name: "No access", external_id: "T_NO_ACCESS")
    reachable = Place.create!(name: "Has access", external_id: "T_HAS_ACCESS")
    leg = FareLeg.create!(external_id: "T_ACCESS_LEG", basis: "per_person", fare_kind: "ticket",
                          confidence: "reported")
    PlaceAccessLeg.create!(place: reachable, fare_leg: leg, option: "A", seq: 1)

    finding = DataIntegrityCheck.new.places_without_access_legs

    assert_equal [unreachable.id], finding[:records].map { |record| record[:id] }
    assert_equal "warning", finding[:severity]
    refute_includes finding[:records].map { |record| record[:id] }, reachable.id
  end

  test "reports orphaned image, history user, and advisory subject references" do
    now = Time.current
    Image.insert_all!([{ imageable_type: "Place", imageable_id: 999_999, seq: 1,
                         local_path: "/missing.jpg", license: "CC BY-SA", created_at: now, updated_at: now }])
    History.insert_all!([{ user_id: 999_999, trip_id: nil, created_at: now, updated_at: now }])
    advisory = Advisory.create!(external_id: "T_ORPHAN_ADVISORY", scope: "place", scope_ref: "MISSING_PLACE",
                               kind: "access", severity: "info", confidence: "unknown", headline: "Missing place")
    checker = DataIntegrityCheck.new

    image_id = Image.find_by!(imageable_id: 999_999).id
    history_id = History.find_by!(user_id: 999_999).id
    assert_equal [image_id], checker.orphaned_image_references[:records].map { |record| record[:id] }
    assert_equal [history_id], checker.orphaned_history_references[:records].map { |record| record[:id] }
    assert_equal [advisory.id], checker.orphaned_advisory_references[:records].map { |record| record[:id] }
  end

  test "accepts existing polymorphic, history user, and advisory references" do
    place = Place.create!(name: "Referenced place", external_id: "T_REFERENCED_PLACE")
    image = Image.create!(imageable: place, seq: 1, local_path: "/places/referenced.jpg", license: "CC BY-SA")
    user = User.create!(email: "integrity@example.test", password: "secret")
    now = Time.current
    History.insert_all!([{ user_id: user.id, trip_id: nil, created_at: now, updated_at: now }])
    history = History.find_by!(user_id: user.id)
    advisory = Advisory.create!(external_id: "T_VALID_ADVISORY", scope: "place", scope_ref: place.external_id,
                               kind: "access", severity: "info", confidence: "unknown", headline: "Known place")
    checker = DataIntegrityCheck.new

    refute_includes record_ids(checker.orphaned_image_references), image.id
    refute_includes record_ids(checker.orphaned_history_references), history.id
    refute_includes record_ids(checker.orphaned_advisory_references), advisory.id
  end

  test "completeness reports missing coordinates with an actionable place identity" do
    place = Place.create!(name: "Unpinned cove", island: "Masbate", external_id: "T_UNPINNED")
    check = DataIntegrityCheck.new

    finding = check.completeness.find { |result| result[:check] == "place_coordinates_missing" }

    assert_equal "warning", finding[:severity]
    assert_includes finding[:records], { id: place.id, label: "Unpinned cove (T_UNPINNED)" }
    assert_match(/survey/i, finding[:description])
  end

  test "complete place records are not reported for missing coordinates" do
    Place.create!(name: "Pinned cove", island: "Masbate", latitude: 12.1, longitude: 123.8,
                  external_id: "T_PINNED")

    refute DataIntegrityCheck.new.completeness.any? { |finding| finding[:check] == "place_coordinates_missing" }
  end

  test "completeness reports an unnamed place, missing island, and missing fare price" do
    now = Time.current
    Place.insert_all!([{ name: nil, external_id: "T_NO_NAME", created_at: now, updated_at: now }])
    island_missing = Place.create!(name: "Unassigned cove", external_id: "T_NO_ISLAND")
    unpriced = FareLeg.create!(external_id: "T_UNPRICED", basis: "per_person", fare_kind: "ticket",
                               confidence: "unknown")

    findings = DataIntegrityCheck.new.completeness

    assert_equal ["Place ##{Place.find_by!(external_id: 'T_NO_NAME').id} (T_NO_NAME)"],
                  findings.find { |result| result[:check] == "place_name_missing" }[:records].map { |record| record[:label] }
    assert_equal [island_missing.id],
                 findings.find { |result| result[:check] == "place_island_missing" }[:records].map { |record| record[:id] }
    assert_equal [unpriced.id],
                 findings.find { |result| result[:check] == "fare_leg_price_missing" }[:records].map { |record| record[:id] }
  end

  test "individual completeness checks are independently callable and exclude valid records" do
    Place.insert_all!([{ name: nil, island: "Masbate", latitude: 12.1, longitude: 123.8,
                         external_id: "T_DIRECT_NO_NAME",
                         created_at: Time.current, updated_at: Time.current }])
    unnamed = Place.find_by!(external_id: "T_DIRECT_NO_NAME")
    unpinned = Place.create!(name: "Unpinned direct", island: "Masbate", external_id: "T_DIRECT_UNPINNED")
    island_missing = Place.create!(name: "Islandless direct", latitude: 12.1, longitude: 123.8,
                                  external_id: "T_DIRECT_ISLANDLESS")
    named = Place.create!(name: "Named cove", island: "Masbate", latitude: 12.1, longitude: 123.8,
                          external_id: "T_DIRECT_NAMED")
    unpriced = FareLeg.create!(external_id: "T_DIRECT_UNPRICED", basis: "per_person", fare_kind: "ticket",
                               confidence: "unknown")
    priced = FareLeg.create!(external_id: "T_DIRECT_PRICED", basis: "per_person", fare_kind: "ticket",
                             amount_min_php: 20, confidence: "reported")
    checker = DataIntegrityCheck.new

    assert_equal [unnamed.id], record_ids(checker.missing_place_names)
    assert_equal [unpinned.id], record_ids(checker.missing_place_coordinates)
    assert_equal [island_missing.id], record_ids(checker.missing_place_islands)
    assert_equal [unpriced.id], record_ids(checker.missing_fare_leg_prices)
    refute_includes record_ids(checker.missing_place_names), named.id
    refute_includes record_ids(checker.missing_place_coordinates), named.id
    refute_includes record_ids(checker.missing_place_islands), named.id
    refute_includes record_ids(checker.missing_fare_leg_prices), priced.id
  end

  test "individual freshness checks are independently callable and distinguish stale from current records" do
    stale = FareLeg.create!(external_id: "T_DIRECT_STALE", basis: "per_person", fare_kind: "ticket",
                            amount_min_php: 20, confidence: "reported", valid_as_of: Date.current - 3.years)
    current = FareLeg.create!(external_id: "T_DIRECT_CURRENT", basis: "per_person", fare_kind: "ticket",
                              amount_min_php: 20, confidence: "reported", valid_as_of: Date.current)

    finding = DataIntegrityCheck.new.stale_fare_prices

    assert_equal [stale.id], record_ids(finding)
    refute_includes record_ids(finding), current.id
    assert_match(/confirm/i, finding[:description])
  end

  test "completeness accepts an assigned island and a fare leg with a price" do
    Place.create!(name: "Assigned cove", island: "Masbate", external_id: "T_ASSIGNED")
    FareLeg.create!(external_id: "T_PRICED", basis: "per_person", fare_kind: "ticket",
                    amount_min_php: 20, confidence: "reported")

    findings = DataIntegrityCheck.new.completeness

    refute findings.any? { |finding| finding[:check] == "place_island_missing" }
    refute findings.any? { |finding| finding[:check] == "fare_leg_price_missing" }
  end

  test "Masbate coordinates detects swapped values and leaves other islands outside the box alone" do
    swapped = Place.create!(name: "Swapped point", island: "Masbate", latitude: 123.8,
                            longitude: 12.1, external_id: "T_SWAPPED")
    Place.create!(name: "Ticao point", island: "Ticao", latitude: 12.8, longitude: 123.9,
                  external_id: "T_TICAO")
    Place.create!(name: "Burias point", island: "Burias", latitude: 12.9, longitude: 123.2,
                  external_id: "T_BURIAS")
    checker = DataIntegrityCheck.new

    findings = checker.masbate_coordinates

    assert_equal 1, findings.length
    assert_equal "masbate_coordinate_outside_bounds", findings.first[:check]
    assert_equal "error", findings.first[:severity]
    assert_equal [swapped.id], findings.first[:records].map { |record| record[:id] }
    assert_match(/swapped/i, findings.first[:description])
  end

  test "Masbate coordinates accepts an in-bounds Masbate point" do
    Place.create!(name: "Correctly pinned", island: "Masbate", latitude: 12.1,
                  longitude: 123.8, external_id: "T_MASBATE_GOOD")

    assert_empty DataIntegrityCheck.new.masbate_coordinates
  end

  test "Masbate coordinates warns about a non-swapped out-of-bounds Masbate point" do
    place = Place.create!(name: "Check this point", island: "Masbate", latitude: 13.0,
                          longitude: 123.8, external_id: "T_MASBATE_OUTSIDE")

    finding = DataIntegrityCheck.new.masbate_coordinates.first

    assert_equal "warning", finding[:severity]
    assert_equal [place.id], finding[:records].map { |record| record[:id] }
  end

  test "freshness reports stale price evidence but accepts current evidence" do
    stale = FareLeg.create!(external_id: "T_OLD_PRICE", basis: "per_person", fare_kind: "ticket",
                            amount_min_php: 20, confidence: "reported", valid_as_of: Date.current - 3.years)
    current = FareLeg.create!(external_id: "T_CURRENT_PRICE", basis: "per_person", fare_kind: "ticket",
                              amount_min_php: 20, confidence: "reported", valid_as_of: Date.current)

    finding = DataIntegrityCheck.new.freshness.find { |result| result[:check] == "fare_price_freshness" }

    assert_equal "warning", finding[:severity]
    assert_equal [stale.id], finding[:records].map { |record| record[:id] }
    refute_includes finding[:records].map { |record| record[:id] }, current.id
    assert_match(/confirm/i, finding[:description])
  end

  test "freshness reports stale schedules, fees, stop details, and prominence, not current evidence" do
    old_date = Date.current - 3.years
    new_date = Date.current
    stale_schedule = FareLeg.create!(external_id: "T_OLD_SCHEDULE", basis: "per_person",
                                     fare_kind: "ticket", confidence: "reported",
                                     schedule_kind: "departures", schedule_as_of: old_date)
    current_schedule = FareLeg.create!(external_id: "T_CURRENT_SCHEDULE", basis: "per_person", fare_kind: "ticket",
                                       confidence: "reported", schedule_kind: "departures", schedule_as_of: new_date)
    place = Place.create!(name: "Fee cove", island: "Masbate", external_id: "T_FEE_PLACE")
    stale_fee = PlaceFee.create!(external_id: "T_OLD_FEE", place: place, label: "Dock fee",
                                 basis: "per_person", confidence: "reported", valid_as_of: old_date)
    current_fee = PlaceFee.create!(external_id: "T_CURRENT_FEE", place: place, label: "Current dock fee",
                                   basis: "per_person", confidence: "reported", valid_as_of: new_date)
    stale_stop = Stop.create!(gtfs_id: "T_OLD_DETAIL", name: "Old detail pier", role: "terminal",
                              detail_as_of: old_date)
    current_stop = Stop.create!(gtfs_id: "T_CURRENT_DETAIL", name: "Current detail pier", role: "terminal",
                                detail_as_of: new_date)
    stale_prominence = Place.create!(name: "Old rank cove", island: "Masbate", external_id: "T_OLD_RANK",
                                     prominence_rank: 1, prominence_tier: "documented",
                                     prominence_as_of: old_date)
    current_prominence = Place.create!(name: "Current rank cove", island: "Masbate", external_id: "T_CURRENT_RANK",
                                       prominence_rank: 2, prominence_tier: "documented", prominence_as_of: new_date)

    checker = DataIntegrityCheck.new
    findings = [checker.stale_fare_schedules, checker.stale_place_fees,
                checker.stale_stop_details, checker.stale_place_prominence]
               .compact.index_by { |finding| finding[:check] }

    assert_equal [stale_schedule.id], findings.fetch("fare_schedule_freshness")[:records].map { |record| record[:id] }
    assert_equal [stale_fee.id], findings.fetch("place_fee_freshness")[:records].map { |record| record[:id] }
    assert_equal [stale_stop.id], findings.fetch("stop_detail_freshness")[:records].map { |record| record[:id] }
    assert_equal [stale_prominence.id], findings.fetch("place_prominence_freshness")[:records].map { |record| record[:id] }
    refute_includes findings.fetch("fare_schedule_freshness")[:records].map { |record| record[:id] }, current_schedule.id
    refute_includes findings.fetch("place_fee_freshness")[:records].map { |record| record[:id] }, current_fee.id
    refute_includes findings.fetch("stop_detail_freshness")[:records].map { |record| record[:id] }, current_stop.id
    refute_includes findings.fetch("place_prominence_freshness")[:records].map { |record| record[:id] }, current_prominence.id
  end

  test "freshness covers route schedules, advisories, and collected last trips" do
    old_date = Date.current - 3.years
    new_date = Date.current
    stale_route = integrity_route("T_OLD_ROUTE_SCHEDULE", schedule_confidence: "reported", schedule_as_of: old_date)
    current_route = integrity_route("T_CURRENT_ROUTE_SCHEDULE", schedule_confidence: "reported", schedule_as_of: new_date)
    stale_advisory = Advisory.create!(external_id: "T_OLD_ADVISORY", scope: "province", kind: "access",
                                      severity: "info", confidence: "reported", headline: "Old advisory",
                                      valid_as_of: old_date)
    current_advisory = Advisory.create!(external_id: "T_CURRENT_ADVISORY", scope: "province", kind: "access", severity: "info",
                                        confidence: "reported", headline: "Current advisory", valid_as_of: new_date)
    leg = FareLeg.create!(external_id: "T_LAST_TRIP_LEG", basis: "per_person", fare_kind: "ticket",
                          confidence: "reported")
    stale_last_trip = LastTrip.create!(fare_leg: leg, board_stop: Stop.create!(gtfs_id: "T_OLD_LAST_TRIP_STOP",
                                                                                name: "Old last trip stop"),
                                       last_departure: "14:00", confidence: "reported", valid_as_of: old_date)
    current_last_trip = LastTrip.create!(fare_leg: leg, board_stop: Stop.create!(gtfs_id: "T_CURRENT_LAST_TRIP_STOP",
                                                                                 name: "Current last trip stop"),
                                         last_departure: "14:00", confidence: "reported", valid_as_of: new_date)

    checker = DataIntegrityCheck.new
    findings = [checker.stale_route_schedules, checker.stale_advisories, checker.stale_last_trips]
               .compact.index_by { |finding| finding[:check] }

    assert_equal [stale_route.id], findings.fetch("route_schedule_freshness")[:records].map { |record| record[:id] }
    assert_equal [stale_advisory.id], findings.fetch("advisory_freshness")[:records].map { |record| record[:id] }
    assert_equal [stale_last_trip.id], findings.fetch("last_trip_freshness")[:records].map { |record| record[:id] }
    refute_includes findings.fetch("route_schedule_freshness")[:records].map { |record| record[:id] }, current_route.id
    refute_includes findings.fetch("advisory_freshness")[:records].map { |record| record[:id] }, current_advisory.id
    refute_includes findings.fetch("last_trip_freshness")[:records].map { |record| record[:id] }, current_last_trip.id
  end

  test "freshness age can be configured through the environment" do
    stale = FareLeg.create!(external_id: "T_CONFIGURED_FRESHNESS", basis: "per_person", fare_kind: "ticket",
                            amount_min_php: 20, confidence: "reported", valid_as_of: Date.current - 10.days)
    previous_value = ENV["DATA_INTEGRITY_FRESHNESS_DAYS"]
    ENV["DATA_INTEGRITY_FRESHNESS_DAYS"] = "5"

    finding = DataIntegrityCheck.new.stale_fare_prices

    assert_includes finding[:records].map { |record| record[:id] }, stale.id
  ensure
    previous_value.nil? ? ENV.delete("DATA_INTEGRITY_FRESHNESS_DAYS") : ENV["DATA_INTEGRITY_FRESHNESS_DAYS"] = previous_value
  end

  test "referential integrity reports a place linked to a stop on a different island" do
    stop = Stop.create!(gtfs_id: "T_OTHER_ISLAND", name: "Other island pier", island: "Ticao")
    place = Place.create!(name: "Masbate cove", island: "Masbate", stop: stop,
                          external_id: "T_WRONG_STOP")

    checker = DataIntegrityCheck.new
    finding = checker.place_stop_island_mismatches

    assert_equal "place_stop_island_mismatch", finding[:check]
    assert_equal "warning", finding[:severity]
    assert_equal [place.id], finding[:records].map { |record| record[:id] }
    assert_match(/boarding stop/i, finding[:description])
    assert_includes checker.referential_integrity, finding
  end

  test "matching place and stop island references are valid" do
    stop = Stop.create!(gtfs_id: "T_MATCHING_ISLAND", name: "Masbate pier", island: "Masbate")
    Place.create!(name: "Masbate cove", island: "Masbate", stop: stop,
                  external_id: "T_MATCHING_STOP")

    checker = DataIntegrityCheck.new
    assert_empty checker.place_stop_island_mismatches
    assert_empty checker.referential_integrity
  end

  test "data check prints severity groups, affected records, and survey actions" do
    place = Place.create!(name: "Task worklist cove", island: "Masbate", external_id: "T_TASK_GAP")
    task = Rake::Task["data:check"]
    task.reenable

    output, = capture_io { task.invoke }

    assert_match(/Errors|No errors/i, output)
    assert_match(/Warnings|No warnings/i, output)
    assert_includes output, "Task worklist cove (T_TASK_GAP)"
    assert_match(/survey/i, output)
    assert_includes output, "Deferred checks (not run)"
    assert_match(/passenger_class_fare_coverage:.*no passenger-class field/i, output)
    assert_equal place.name, place.reload.name
  end

  private

  def integrity_route(gtfs_id, schedule_confidence: "unknown", schedule_as_of: nil)
    agency = Agency.create!(gtfs_id: "AGENCY_#{gtfs_id}", name: "Integrity agency", timezone: "Asia/Manila")
    vehicle = Vihicle.create!(name: "Integrity vehicle")
    Route.create!(gtfs_id: gtfs_id, agency: agency, vihicle: vehicle, short_name: "Route #{gtfs_id}",
                  schedule_confidence: schedule_confidence, schedule_as_of: schedule_as_of)
  end

  def create_trip_with_zones(route, zones)
    service = Service.create!(gtfs_id: "SERVICE_#{route.gtfs_id}", start_date: Date.current,
                              end_date: Date.current + 1.day)
    trip = Trip.create!(gtfs_id: "TRIP_#{route.gtfs_id}", route: route, service: service)
    zones.each_with_index do |zone, index|
      stop = Stop.create!(gtfs_id: "STOP_#{route.gtfs_id}_#{index}", name: "Stop #{index}", zone_id: zone)
      StopTime.create!(trip: trip, stop: stop, stop_sequence: index + 1)
    end
  end

  def record_ids(finding)
    (finding&.fetch(:records, []) || []).map { |record| record[:id] }
  end
end
