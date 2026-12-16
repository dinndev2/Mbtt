require "test_helper"

class ProximityControllerTest < ActionDispatch::IntegrationTest
  def setup
    @place = Place.find_by!(name: "Buntod Reef Marine Sanctuary")
    Place.create!(
      external_id: "P_FARTHER", name: "Nearby Falls", island: "Masbate",
      latitude: 12.354, longitude: 123.639, coord_status: "verified"
    )
    @category = Category.find_by!(slug: "sea")
    @vehicle = Vihicle.find_by!(slug: "ferry")
    @place.categories << @category
    @place.vihicles << @vehicle

    @terminal = Stop.find_by!(gtfs_id: "S_MASBATE_MARKET")
    @terminal.update!(role: "gateway")
  end

  test "nearby returns places and terminal records ordered by PostGIS distance" do
    get "/api/v1/nearby", params: { latitude: 12.353, longitude: 123.639, radius_km: 3 }

    assert_response :success
    results = response_body.fetch("results")
    assert_equal %w[place place terminal], results.map { |result| result.fetch("type") }
    assert_equal ["Buntod Reef Marine Sanctuary", "Nearby Falls"], results.first(2).map { |result| result.fetch("name") }
    assert_equal 0.0, results.first.fetch("distance_meters")
    assert_in_delta 111.2, results.second.fetch("distance_meters"), 1.0
    assert_operator results.first.fetch("distance_meters"), :<, results.second.fetch("distance_meters")
  end

  test "latitude and longitude are passed in the documented order" do
    get "/api/v1/nearby", params: { latitude: 12.353, longitude: 123.639, type: "place", radius_km: 3 }

    assert_response :success
    assert_equal ["Buntod Reef Marine Sanctuary", "Nearby Falls"], response_body.fetch("results").map { |result| result.fetch("name") }

    get "/api/v1/nearby", params: { latitude: 123.639, longitude: 12.353 }
    assert_response :unprocessable_content
    assert_match(/latitude/i, response_body.fetch("error"))
  end

  test "category, vehicle, and type filters compose" do
    get "/api/v1/nearby", params: {
      latitude: 12.353, longitude: 123.639, category: "sea", vehicle_type: "ferry", type: "place"
    }

    assert_response :success
    assert_equal ["Buntod Reef Marine Sanctuary"], response_body.fetch("results").map { |result| result.fetch("name") }

    get "/api/v1/nearby", params: { latitude: 12.353, longitude: 123.639, category: "sea" }
    assert_response :success
    assert_equal ["Buntod Reef Marine Sanctuary"], response_body.fetch("results").map { |result| result.fetch("name") }
  end

  test "nearest terminal includes schedule-derived hours and open state" do
    FareLeg.create!(
      external_id: "L_MARKET_WINDOW", from_stop: @terminal, amount_min_php: 20,
      basis: "per_person", fare_kind: "ticket", schedule_kind: "window",
      service_start: "06:00", service_end: "18:00", schedule_confidence: "reported"
    )

    travel_to Time.zone.local(2026, 10, 26, 9, 0, 0) do
      get "/api/v1/terminals/nearest", params: { latitude: 12.3705, longitude: 123.6228 }
    end

    assert_response :success
    terminal = response_body.fetch("terminals").first
    assert_equal "Masbate City Public Market", terminal.fetch("name")
    assert_equal "06:00", terminal.fetch("operating_hours").first.fetch("start")
    assert_equal "18:00", terminal.fetch("operating_hours").first.fetch("end")
    assert_equal true, terminal.fetch("open_now")
    assert_equal 0.0, terminal.fetch("distance_meters")
  end

  test "unknown terminal hours remain null and unmatched searches return empty arrays" do
    get "/api/v1/terminals/nearest", params: { latitude: 12.3705, longitude: 123.6228 }

    assert_response :success
    assert_nil response_body.fetch("terminals").first.fetch("open_now")
    assert_equal [], response_body.fetch("terminals").first.fetch("operating_hours")

    get "/api/v1/nearby", params: {
      latitude: 0, longitude: 0, radius_km: 0.01, type: "place"
    }
    assert_response :success
    assert_equal [], response_body.fetch("results")
  end

  test "invalid coordinates, filters, limits, and radii return clear 422 errors" do
    [
      { latitude: "NaN", longitude: 123.639 },
      { latitude: 12.353, longitude: 123.639, radius_km: 50.1 },
      { latitude: 12.353, longitude: 123.639, type: "stop" },
      { latitude: 12.353, longitude: 123.639, category: "missing-category" },
      { latitude: 12.353, longitude: 123.639, limit: 0 }
    ].each do |params|
      get "/api/v1/nearby", params: params
      assert_response :unprocessable_content
      assert response_body.fetch("error").present?
    end
  end

  test "the indexed geography expression is available to the radius query plan" do
    connection = ActiveRecord::Base.connection
    connection.execute("SET enable_seqscan = off")
    plan = ProximitySearch.new(latitude: 12.353, longitude: 123.639).places.explain

    assert_match(/index_places_on_geography/i, plan)
  ensure
    connection&.execute("SET enable_seqscan = on")
  end

  private

  def response_body
    @response_body = JSON.parse(response.body)
  end
end
