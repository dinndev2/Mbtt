require "test_helper"

class ProximitySearchTest < ActionDispatch::IntegrationTest
  PLACES_URL = "/api/v1/nearby"
  TERMINALS_URL = "/api/v1/terminals/nearest"
  ORIGIN = { latitude: 12.363, longitude: 123.65 }.freeze

  def setup
    @near_place = place("P_NEAR", "Near Reef", 12.3635, 123.6505)
    @far_place = place("P_FAR", "Far Reef", 12.4, 123.691)
    @near_station = terminal("T_NEAR", "Masbate City Port", 12.3635, 123.6505)
    @far_station = terminal("T_FAR", "Far Port", 12.4, 123.691)
  end

  test "nearby places are radius filtered, nearest first, and report accurate meter distances" do
    sql = capture_sql do
      get PLACES_URL, params: ORIGIN.merge(radius_km: 1)
    end

    assert_response :success
    results = response_json.fetch("results").select { |result| result.fetch("type") == "place" }
    assert_equal [ "Near Reef" ], results.map { |result| result.fetch("name") }
    assert_in_delta 77, results.first.fetch("distance_meters"), 15
    assert sql.any? { |statement| statement.match?(/ST_DWithin/i) }, "radius filtering should use PostGIS ST_DWithin"
  end

  test "known Masbate points are ordered by distance and coordinates are longitude latitude safe" do
    near = place("P_100M", "One hundred meters", 12.3639, 123.65)
    middle = place("P_500M", "Five hundred meters", 12.363, 123.655)

    get PLACES_URL, params: ORIGIN.merge(radius_km: 1)

    assert_response :success
    results = response_json.fetch("results").select { |result| result.fetch("type") == "place" }
    by_name = results.index_by { |result| result.fetch("name") }
    assert_equal [ near.name, middle.name, @near_place.name ], results.map { |result| result.fetch("name") }
    assert_in_delta 44, by_name.fetch(near.name).fetch("distance_meters"), 15
    assert_in_delta 543, by_name.fetch(middle.name).fetch("distance_meters"), 25

    get PLACES_URL, params: { latitude: 123.65, longitude: 12.363, radius_km: 1 }
    assert_response :unprocessable_entity
    assert_match(/latitude|coordinate/i, response_json.fetch("error").to_s)
  end

  test "invalid coordinates and radii above the supported cap return useful 422 errors" do
    [
      { latitude: 91, longitude: 123.65 },
      { latitude: 12.363, longitude: 181 },
      { latitude: "not-a-number", longitude: 123.65 }
    ].each do |coordinates|
      get PLACES_URL, params: coordinates.merge(radius_km: 1)
      assert_response :unprocessable_entity
      assert response_json.fetch("error").present?
    end

    get PLACES_URL, params: ORIGIN.merge(radius_km: 50.001)
    assert_response :unprocessable_entity
    assert_match(/50|radius/i, response_json.fetch("error").to_s)
  end

  test "category and vehicle type filters combine without broadening the result" do
    category = Category.create!(name: "Test Beach", slug: "nearby-test-beach")
    boat = Vihicle.create!(name: "Test Boat", slug: "nearby-test-boat", route_type: :ferry)
    unrelated = place("P_OTHER_FILTER", "Other nearby place", 12.3632, 123.6502)
    [ @near_place, unrelated ].each do |record|
      PlaceCategory.create!(place: record, category: category)
      PlaceVihicle.create!(place: record, vihicle: boat)
    end
    PlaceCategory.create!(place: unrelated, category: Category.create!(name: "City", slug: "city"))

    get PLACES_URL, params: ORIGIN.merge(radius_km: 1, category: "nearby-test-beach", vehicle_type: "nearby-test-boat")

    assert_response :success
    places = response_json.fetch("results").select { |result| result.fetch("type") == "place" }
    assert_equal [ "Other nearby place", "Near Reef" ], places.map { |result| result.fetch("name") }
  end

  test "terminal results expose known scheduled windows and an open state, without inventing hours" do
    bus = Vihicle.find_or_create_by!(slug: "scheduled-bus") { |record| record.name = "Scheduled Bus"; record.route_type = :bus }
    FareLeg.create!(
      external_id: "T_NEAR_SERVICE", from_stop: @near_station, vihicle: bus,
      basis: "per_person", fare_kind: "ticket", confidence: "reported", covers_pax: 1,
      schedule_kind: "window", service_start: "06:00", service_end: "18:00",
      service_days: "daily", schedule_confidence: "reported"
    )

    travel_to(Time.zone.local(2026, 1, 5, 12)) do
      get TERMINALS_URL, params: ORIGIN.merge(radius_km: 1)
    end

    assert_response :success
    terminal = response_json.fetch("terminals").sole
    assert_equal "Masbate City Port", terminal.fetch("name")
    assert_in_delta 77, terminal.fetch("distance_meters"), 15
    assert_equal [ { "service_start" => "06:00", "service_end" => "18:00", "service_days" => "daily" } ], terminal.fetch("operating_hours")
    assert_equal true, terminal.fetch("is_open")

    unscheduled = terminal("T_UNSCHEDULED", "Unscheduled Port", 12.3632, 123.6502)
    get TERMINALS_URL, params: { latitude: 12.363, longitude: 123.65, radius_km: 1 }
    assert_response :success
    no_schedule = response_json.fetch("terminals").find { |result| result.fetch("name") == unscheduled.name }
    assert_equal [], no_schedule.fetch("operating_hours")
    assert_nil no_schedule.fetch("is_open")
  end

  test "empty searches return an empty collection and terminal limits are capped" do
    get TERMINALS_URL, params: { latitude: 12.363, longitude: 123.65, radius_km: 0.01 }
    assert_response :success
    assert_equal [], response_json.fetch("terminals")

    get TERMINALS_URL, params: ORIGIN.merge(radius_km: 1)
    assert_response :success
    assert_equal [ "Masbate City Port" ], response_json.fetch("terminals").map { |result| result.fetch("name") }
    assert_in_delta 77, response_json.fetch("terminals").first.fetch("distance_meters"), 15

    get TERMINALS_URL, params: ORIGIN
    assert_response :success
    assert_equal 10.0, response_json.fetch("meta").fetch("radius_km")
    assert_equal 20, response_json.fetch("meta").fetch("limit")

    52.times do |index|
      terminal("T_LIMIT_#{index}", "Limit port #{index}", 12.363 + index / 1_000_000.0, 123.65)
    end
    get TERMINALS_URL, params: ORIGIN.merge(radius_km: 1, limit: 100)
    assert_response :success
    assert_equal 50, response_json.fetch("terminals").length
  end

  test "nearby endpoint defaults and place result limit are bounded" do
    52.times do |index|
      place("P_LIMIT_#{index}", "Limit place #{index}", 12.363 + index / 1_000_000.0, 123.65)
    end

    get PLACES_URL, params: ORIGIN
    assert_response :success
    assert_operator response_json.fetch("results").length, :<=, 20
    assert response_json.key?("meta"), "the response documents effective defaults and limits"
    assert_equal 20, response_json.fetch("meta").fetch("limit")
    assert_equal 10.0, response_json.fetch("meta").fetch("radius_km")

    get PLACES_URL, params: ORIGIN.merge(radius_km: 1, limit: 100)
    assert_response :success
    assert_equal 50, response_json.fetch("results").length
  end

  test "the geography GIST index is available to the radius query plan" do
    connection = ActiveRecord::Base.connection
    assert_equal "PostgreSQL", connection.adapter_name
    spatial_column = Place.columns.find { |column| column.sql_type.match?(/geography/i) }
    assert spatial_column, "places should persist a PostGIS geography column"

    indexes = connection.indexes(:places).select { |index| index.using == :gist && index.columns.include?(spatial_column.name) }
    assert_not_empty indexes, "the geography column needs a GIST index"

    quoted_column = connection.quote_column_name(spatial_column.name)
    plan = nil
    connection.execute("SET LOCAL enable_seqscan = off")
    plan = connection.execute(<<~SQL).to_a
      EXPLAIN SELECT id FROM places
      WHERE ST_DWithin(#{quoted_column}, ST_SetSRID(ST_MakePoint(123.65, 12.363), 4326)::geography, 1000)
    SQL
    assert_match(/#{Regexp.escape(indexes.first.name)}/i, plan.to_s)
  end

  private

  def response_json
    JSON.parse(response.body)
  end

  def place(external_id, name, latitude, longitude)
    Place.create!(external_id: external_id, name: name, latitude: latitude, longitude: longitude, island: "Masbate")
  end

  def terminal(gtfs_id, name, latitude, longitude)
    Stop.create!(gtfs_id: gtfs_id, name: name, latitude: latitude, longitude: longitude,
                 island: "Masbate", location_type: :station)
  end

  def capture_sql
    statements = []
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, _start, _finish, _id, payload|
      statements << payload[:sql] unless payload[:name] == "SCHEMA"
    end
    yield
    statements
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
  end
end
