require "test_helper"

class ProximitySearchTest < ActionDispatch::IntegrationTest
  MASBATE = { latitude: 12.371, longitude: 123.622 }.freeze

  setup do
    @category = Category.create!(name: "Beach", slug: "beach")
    @road = Vihicle.create!(name: "Jeepney", slug: "jeepney", route_type: :road)
    @ferry = Vihicle.create!(name: "Ferry", slug: "ferry", route_type: :ferry)

    @near = place("Near beach", 12.371, 123.623, categories: [ @category ], vihicles: [ @road ])
    @far = place("Far beach", 12.371, 123.700, categories: [ @category ], vihicles: [ @road ])
    place("Wrong category", 12.371, 123.624)

    @terminal_near = terminal("Near port", 12.372, 123.623)
    @terminal_far = terminal("Far port", 12.372, 123.650)
  end

  test "nearby returns places and terminals together in nearest-first order with metre distances" do
    get api_v1_nearby_url, params: MASBATE.merge(radius_km: 10)

    assert_response :success
    results = response_json.fetch("results")
    assert_equal [ "Near beach", "Near port", "Wrong category", "Far port", "Far beach" ], results.map { |row| row.fetch("name") }
    assert results.all? { |row| row.fetch("distance_meters").is_a?(Numeric) }
    assert_operator results.first.fetch("distance_meters"), :>, 0
    assert_operator results.first.fetch("distance_meters"), :<, 200
    assert_in_delta 108.6, results.first.fetch("distance_meters"), 2

    get api_v1_nearby_url, params: MASBATE.merge(radius_km: 0.2)
    assert_response :success
    assert_equal [ "Near beach", "Near port" ], response_json.fetch("results").map { |row| row.fetch("name") }
  end

  test "nearby applies category and vehicle filters and returns an honest empty collection" do
    get api_v1_nearby_url, params: MASBATE.merge(radius_km: 10, type: "beach", vehicle_type: "jeepney")
    assert_response :success
    assert_equal [ "Near beach", "Far beach" ], response_json.fetch("results").map { |row| row.fetch("name") }

    get api_v1_nearby_url, params: MASBATE.merge(radius_km: 0.01, type: "beach", vehicle_type: "ferry")
    assert_response :success
    assert_equal [], response_json.fetch("results")
  end

  test "nearby validates coordinates, radius and type with useful 422 responses" do
    get api_v1_nearby_url, params: { latitude: 91, longitude: 123, radius_km: 1 }
    assert_response :unprocessable_content
    assert_match(/latitude/i, response_json.fetch("error"))

    get api_v1_nearby_url, params: { latitude: 12, longitude: 181, radius_km: 1 }
    assert_response :unprocessable_content
    assert_match(/longitude/i, response_json.fetch("error"))

    get api_v1_nearby_url, params: MASBATE.merge(radius_km: 101)
    assert_response :unprocessable_content
    assert_match(/100/, response_json.fetch("error"))

    get api_v1_nearby_url, params: MASBATE.merge(radius_km: 1, type: "missing")
    assert_response :unprocessable_content
    assert_match(/type/i, response_json.fetch("error"))
  end

  test "nearest terminals are ordered and include distance, known hours and open state" do
    leg = FareLeg.create!(external_id: "known-hours", from_stop: @terminal_near,
      basis: "per_person", fare_kind: "ticket", confidence: "reported",
      schedule_kind: "window", service_start: "00:00", service_end: "23:59",
      schedule_confidence: "reported")
    FareLeg.create!(external_id: "unknown-hours", from_stop: @terminal_far,
      basis: "per_person", fare_kind: "ticket", confidence: "reported",
      schedule_kind: "unknown", schedule_confidence: "unknown")

    get api_v1_nearest_terminals_url, params: MASBATE.merge(limit: 1)

    assert_response :success
    result = response_json.fetch("terminals").sole
    assert_equal "Near port", result.fetch("name")
    assert_operator result.fetch("distance_meters"), :>, 0
    assert_equal [ { "opens_at" => "00:00", "closes_at" => "23:59" } ], result.fetch("operating_hours")
    assert_equal @terminal_near.open_at?, result.fetch("is_open")
    assert_equal leg.from_stop.id, result.fetch("id")
  end

  test "unknown schedules remain unknown and invalid nearest coordinates are rejected" do
    get api_v1_nearest_terminals_url, params: MASBATE.merge(limit: 2)
    assert_response :success
    unknown = response_json.fetch("terminals").find { |row| row.fetch("name") == "Near port" }
    assert_nil unknown.fetch("operating_hours")
    assert_equal "unknown", unknown.fetch("is_open")

    FareLeg.create!(external_id: "ferry-service", from_stop: @terminal_far, vihicle: @ferry,
      basis: "per_person", fare_kind: "ticket", confidence: "reported",
      schedule_kind: "unknown", schedule_confidence: "unknown")
    get api_v1_nearest_terminals_url, params: MASBATE.merge(vehicle_type: "ferry")
    assert_response :success
    assert_equal [ "Far port" ], response_json.fetch("terminals").map { |row| row.fetch("name") }

    get api_v1_nearest_terminals_url, params: { latitude: 12, longitude: 123, vehicle_type: "unknown" }
    assert_response :unprocessable_content
    assert_match(/vehicle_type/i, response_json.fetch("error"))

    get api_v1_nearest_terminals_url, params: MASBATE.merge(limit: 101)
    assert_response :unprocessable_content
    assert_match(/limit/i, response_json.fetch("error"))
  end

  private

  def response_json = JSON.parse(response.body)

  def place(name, latitude, longitude, categories: [], vihicles: [])
    record = Place.create!(name: name, latitude: latitude, longitude: longitude, coord_status: "verified")
    categories.each { |category| record.categories << category }
    vihicles.each { |vihicle| record.vihicles << vihicle }
    record
  end

  def terminal(name, latitude, longitude)
    Stop.create!(gtfs_id: name.parameterize, name: name, location_type: :station,
      latitude: latitude, longitude: longitude)
  end
end
