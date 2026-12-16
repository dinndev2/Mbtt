require "test_helper"

class ProximitySearchTest < ActiveSupport::TestCase
  setup do
    @origin = { latitude: 12.369, longitude: 123.622 }
    @near = Place.create!(name: "Nearby beach", latitude: 12.370, longitude: 123.622)
    @far = Place.create!(name: "Distant beach", latitude: 12.8, longitude: 123.9)
  end

  test "nearby places are radius-filtered and ordered by spherical distance" do
    results = ProximitySearch.new(**@origin, radius_km: 0.5).nearby_places

    assert_equal [ @near ], results
    assert_operator results.first.distance_meters, :>, 0
    assert_operator results.first.distance_meters, :<, 200
  end

  test "point construction uses longitude then latitude" do
    results = ProximitySearch.new(latitude: 12.370, longitude: 123.622, radius_km: 1).nearby_places

    assert_equal [ @near ], results
  end

  test "category and vehicle filters can be combined" do
    category = categories(:one)
    vehicle = vihicles(:one)
    @near.categories << category
    @near.vihicles << vehicle
    @far.categories << category

    results = ProximitySearch.new(**@origin, radius_km: 50,
                                  category: category.slug, vehicle: vehicle.slug).nearby_places

    assert_equal [ @near ], results
  end

  test "radius is capped at fifty kilometres" do
    results = ProximitySearch.new(**@origin, radius_km: 500).nearby_places

    refute_includes results, @far
  end

  test "nearby query can use its GiST location index" do
    connection = ActiveRecord::Base.connection
    connection.execute("SET enable_seqscan = off")
    plan = ProximitySearch.new(**@origin, radius_km: 5).nearby_places.explain

    assert_match(/index_places_on_location/i, plan)
  ensure
    connection&.execute("SET enable_seqscan = on")
  end
end
