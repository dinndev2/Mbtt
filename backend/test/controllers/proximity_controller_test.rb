require "test_helper"

class ProximityControllerTest < ActionDispatch::IntegrationTest
  setup do
    @latitude = 12.3694
    @longitude = 123.6239
    @category = Category.create!(name: "Beach", slug: "beach")
    @vehicle = Vihicle.create!(name: "Ferry", slug: "ferry", route_type: :ferry)

    @near_place = Place.create!(name: "Masbate City Beach", latitude: @latitude + 0.001,
                                longitude: @longitude)
    @closer_place = Place.create!(name: "Closer Masbate Beach", latitude: @latitude + 0.0002,
                                  longitude: @longitude)
    @far_place = Place.create!(name: "Far Beach", latitude: @latitude + 0.02,
                               longitude: @longitude)
    PlaceCategory.create!(place: @near_place, category: @category)
    PlaceVihicle.create!(place: @near_place, vihicle: @vehicle)

    @terminal = Stop.create!(gtfs_id: "MASBATE_TERMINAL", name: "Masbate City Terminal",
                             latitude: @latitude, longitude: @longitude,
                             location_type: :station)
    @far_terminal = Stop.create!(gtfs_id: "FAR_TERMINAL", name: "Far Terminal",
                                 latitude: @latitude + 0.02, longitude: @longitude,
                                 location_type: :station)
    @other_stop = Stop.create!(gtfs_id: "OTHER_STOP", name: "Other stop",
                               latitude: @latitude + 0.01, longitude: @longitude)
    FareLeg.create!(external_id: "MASBATE_FERRY", from_stop: @terminal, to_stop: @other_stop,
                    vihicle: @vehicle, basis: "per_person", covers_pax: 1, fare_kind: "ticket",
                    confidence: "published", schedule_kind: "window", service_start: "06:00",
                    service_end: "18:00", service_days: "monday", schedule_confidence: "published")
  end

  test "nearby filters places and terminals by proximity and returns nearest first in metres" do
    get "/api/v1/nearby", params: coordinates.merge(radius_km: 0.5)

    assert_response :success
    body = response.parsed_body
    assert_equal [@closer_place.name, @near_place.name], body.fetch("places").map { |result| result.fetch("name") }
    assert_equal [@terminal.name], body.fetch("terminals").map { |result| result.fetch("name") }
    assert_in_delta 111.2, body.fetch("places").first.fetch("distance_meters"), 0.3
    assert_operator body.fetch("places").first.fetch("distance_meters"), :<,
                     body.fetch("terminals").first.fetch("distance_meters") + 0.1
  end

  test "category and vehicle filters combine on nearby places, and vehicle filters terminals" do
    get "/api/v1/nearby", params: coordinates.merge(radius_km: 0.5, category: "beach", vehicle_type: "ferry")

    assert_response :success
    assert_equal [@near_place.name], response.parsed_body.fetch("places").map { |result| result.fetch("name") }

    get "/api/v1/nearby", params: coordinates.merge(radius_km: 0.5, category: "missing", vehicle_type: "ferry")
    assert_response :success
    assert_empty response.parsed_body.fetch("places")
    assert_equal [@terminal.name], response.parsed_body.fetch("terminals").map { |result| result.fetch("name") }
  end

  test "nearest terminals return operating hours and derive open status from a supported schedule" do
    travel_to Time.utc(2026, 10, 26, 2) do # Monday, 10:00 in Asia/Manila.
      get "/api/v1/terminals/nearest", params: coordinates.merge(vehicle_type: "ferry", limit: 1)
    end

    assert_response :success
    terminal = response.parsed_body.fetch("terminals").first
    assert_equal @terminal.name, terminal.fetch("name")
    assert_equal [{ "start" => "06:00", "end" => "18:00" }], terminal.fetch("operating_hours")
    assert_equal "open", terminal.fetch("open_status")
  end

  test "nearest terminals report unknown when schedule evidence cannot establish opening" do
    get "/api/v1/terminals/nearest", params: coordinates.merge(limit: 2)

    assert_response :success
    far = response.parsed_body.fetch("terminals").find { |result| result.fetch("name") == @far_terminal.name }
    assert_equal "unknown", far.fetch("open_status")
    assert_empty far.fetch("operating_hours")
  end

  test "both endpoints reject invalid coordinates and nearby caps the radius" do
    ["/api/v1/nearby", "/api/v1/terminals/nearest"].each do |path|
      get path, params: coordinates.merge(latitude: 91)
      assert_response :unprocessable_entity
      assert response.parsed_body.fetch("error").present?

      get path, params: coordinates.merge(longitude: 181)
      assert_response :unprocessable_entity
      assert response.parsed_body.fetch("error").present?
    end

    get "/api/v1/nearby", params: coordinates.merge(radius_km: 101)
    assert_response :unprocessable_entity
    assert_match(/radius/i, response.parsed_body.fetch("error"))
  end

  test "valid coordinates are interpreted as latitude then longitude" do
    get "/api/v1/nearby", params: coordinates.merge(radius_km: 1)

    assert_response :success
    assert_equal [@closer_place.name, @near_place.name], response.parsed_body.fetch("places").map { |result| result.fetch("name") }
  end

  test "returns empty collections when nothing is within the requested radius" do
    get "/api/v1/nearby", params: coordinates.merge(latitude: -12.3694, longitude: -123.6239, radius_km: 1)

    assert_response :success
    assert_empty response.parsed_body.fetch("places")
    assert_empty response.parsed_body.fetch("terminals")
  end

  test "the coordinate expression uses the place GIST index for proximity filtering" do
    connection = ActiveRecord::Base.connection
    connection.execute("SET enable_seqscan = off")
    plan = connection.execute(<<~SQL).values.flatten.join("\n")
      EXPLAIN SELECT id FROM places
      WHERE ST_DWithin(
        #{ProximitySearch::PLACE_GEOGRAPHY_EXPRESSION},
        ST_SetSRID(ST_MakePoint(#{@longitude}, #{@latitude}), 4326)::geography,
        1000
      )
    SQL
    assert_includes plan, ProximitySearch::PLACE_INDEX_NAME
  ensure
    connection&.execute("SET enable_seqscan = on")
  end

  private

  def coordinates
    { latitude: @latitude, longitude: @longitude }
  end
end
