require "test_helper"

class ProximityControllerTest < ActionDispatch::IntegrationTest
  setup do
    @place = places(:one)
    @terminal = stops(:one)
    @place.save!
    places(:two).save!
    @terminal.update!(location_type: :station)
  end

  test "nearby returns matching places nearest first with metre distances" do
    get "/api/v1/nearby", params: { lat: @place.latitude, lng: @place.longitude, radius: 5_000 }

    assert_response :success
    results = body.fetch("places")
    assert_equal [ @place.id, places(:two).id ], results.map { |place| place.fetch("id") }
    assert_in_delta 0, results.first.fetch("distance_meters"), 0.1
    assert_operator results.last.fetch("distance_meters"), :>, results.first.fetch("distance_meters")
    assert_in_delta 4_244, results.last.fetch("distance_meters"), 25
  end

  test "nearby applies category and vehicle filters together" do
    @place.vihicles << vihicles(:two)

    get "/api/v1/nearby", params: {
      lat: @place.latitude, lng: @place.longitude,
      category: categories(:one).slug, vehicle: vihicles(:two).slug
    }

    assert_response :success
    assert_equal [ @place.id ], body.fetch("places").map { |place| place.fetch("id") }
  end

  test "nearby type and radius narrow membership without changing empty response shape" do
    get "/api/v1/nearby", params: {
      lat: @place.latitude, lng: @place.longitude, radius: 100, type: "place"
    }

    assert_response :success
    assert_equal [ @place.id ], body.fetch("places").map { |place| place.fetch("id") }
    assert_equal [], body.fetch("terminals")
  end

  test "nearby rejects invalid coordinates and radii above the cap" do
    get "/api/v1/nearby", params: { lat: 123, lng: 123 }
    assert_response :unprocessable_content
    assert_match(/latitude/, body.fetch("error"))

    get "/api/v1/nearby", params: { lat: 12.37, lng: 123.62, radius: 50_001 }
    assert_response :unprocessable_content
    assert_match(/radius/, body.fetch("error"))
  end

  test "nearby returns empty collections when nothing matches" do
    get "/api/v1/nearby", params: { lat: -80, lng: 0, radius: 100 }

    assert_response :success
    assert_equal [], body.fetch("places")
    assert_equal [], body.fetch("terminals")
  end

  test "nearest terminals preserve latitude and longitude order and expose known hours" do
    @terminal.update!(opens_at: "00:00", closes_at: "23:59")

    get "/api/v1/terminals/nearest", params: {
      lat: @terminal.latitude, lng: @terminal.longitude, radius: 10_000, limit: 1
    }

    assert_response :success
    terminal = body.fetch("terminals").first
    assert_equal @terminal.id, terminal.fetch("id")
    assert_in_delta 0, terminal.fetch("distance_meters"), 0.1
    assert_equal "00:00", terminal.dig("operating_hours", "opens_at")
    assert_equal "23:59", terminal.dig("operating_hours", "closes_at")
    assert_equal true, terminal.fetch("is_open")
  end

  test "terminal hours and open state stay unknown when hours are absent" do
    @terminal.update!(opens_at: nil, closes_at: nil)

    get "/api/v1/terminals/nearest", params: { lat: @terminal.latitude, lng: @terminal.longitude }

    terminal = body.fetch("terminals").first
    assert_nil terminal.fetch("operating_hours")
    assert_nil terminal.fetch("is_open")
  end

  test "the proximity filter can use the geography GIST index" do
    search = ProximitySearch.new(latitude: 12.37, longitude: 123.62, radius_meters: 5_000)
    ActiveRecord::Base.connection.execute("SET LOCAL enable_seqscan = off")
    plan = search.places_relation.explain

    assert_match(/index_places_on_location/, plan)
    assert_match(/ST_DWithin/, search.places_relation.to_sql)
  end

  private

  def body
    @body ||= JSON.parse(response.body)
  end
end
