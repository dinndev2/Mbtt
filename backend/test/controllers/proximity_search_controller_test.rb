require "test_helper"

class ProximitySearchControllerTest < ActionDispatch::IntegrationTest
  test "nearby endpoint returns places and terminals nearest-first with distances" do
    nearest = Stop.create!(gtfs_id: "TERMINAL_NEAR", name: "Masbate Port",
                           latitude: 12.370, longitude: 123.622, location_type: :station)
    Stop.create!(gtfs_id: "TERMINAL_FAR", name: "Far Port",
                 latitude: 12.4, longitude: 123.65, location_type: :station)
    place = Place.create!(name: "Buntod Reef", latitude: 12.371, longitude: 123.622,
                          coord_status: "town_centroid")

    get "/api/v1/nearby", params: { lat: "12.369", lon: "123.622", radius_km: "5" }

    assert_response :ok
    body = response.parsed_body
    assert_equal place.id, body.fetch("places").first.fetch("id")
    assert_equal true, body.fetch("places").first.fetch("coordinates_approximate")
    assert_operator body.fetch("places").first.fetch("distance_meters"), :>, 0
    assert_equal nearest.id, body.fetch("terminals").first.fetch("id")
    assert_equal "unknown", body.fetch("terminals").first.fetch("operating_state")
  end

  test "nearby endpoint rejects missing and out-of-range coordinates" do
    get "/api/v1/nearby", params: { lat: "12.3" }
    assert_response :unprocessable_entity
    assert_match(/lon/i, response.parsed_body.fetch("error"))

    get "/api/v1/nearby", params: { lat: "91", lon: "123" }
    assert_response :unprocessable_entity
    assert_match(/latitude/i, response.parsed_body.fetch("error"))
  end

  test "nearby endpoint rejects unsupported types and invalid radii" do
    get "/api/v1/nearby", params: { lat: "12", lon: "123", type: "unknown" }
    assert_response :unprocessable_entity

    get "/api/v1/nearby", params: { lat: "0", lon: "0", type: "place" }
    assert_response :ok

    get "/api/v1/nearby", params: { lat: "12", lon: "123", radius_km: "zero" }
    assert_response :unprocessable_entity
  end

  test "valid nearby query without matches returns empty collections" do
    get "/api/v1/nearby", params: { lat: "0", lon: "0", radius_km: "1" }

    assert_response :ok
    assert_equal [], response.parsed_body.fetch("places")
    assert_equal [], response.parsed_body.fetch("terminals")
  end

  test "nearest terminal endpoint validates limit and returns an empty collection" do
    get "/api/v1/terminals/nearest", params: { lat: "0", lon: "0", limit: "21" }
    assert_response :unprocessable_entity

    get "/api/v1/terminals/nearest", params: { lat: "0", lon: "0", limit: "5" }
    assert_response :ok
    assert_equal [], response.parsed_body.fetch("terminals")
  end

  test "nearest terminal search is not limited to the nearby endpoint radius" do
    terminal = Stop.create!(gtfs_id: "TERMINAL_OUTSIDE_NEARBY", name: "Distant Port",
                            latitude: 12.5, longitude: 123.8, location_type: :station)

    get "/api/v1/terminals/nearest", params: { lat: "12.369", lon: "123.622" }

    assert_response :ok
    results = response.parsed_body.fetch("terminals")
    assert_equal terminal.id, results.first.fetch("id")
    assert_operator results.first.fetch("distance_meters"), :>, 5_000
  end
end
