require "test_helper"

class PlaceTest < ActiveSupport::TestCase
  test "can belong to several categories" do
    places(:one).categories << categories(:two)

    assert_equal [ "City", "Sea" ], places(:one).categories.map(&:name).sort
  end

  test "points at the stop to board for" do
    assert_equal stops(:one), places(:one).stop
    assert_includes categories(:one).places, places(:one)
  end

  test "builds geography location from longitude then latitude" do
    place = Place.new(name: "Masbate City", latitude: 12.3694, longitude: 123.6300)

    assert place.valid?
    assert_in_delta 123.6300, place.location.x, 0.000001
    assert_in_delta 12.3694, place.location.y, 0.000001
  end

  test "clears geography location when either coordinate is missing" do
    place = places(:one)
    assert place.valid?
    assert_not_nil place.location

    place.latitude = nil
    assert place.valid?
    assert_nil place.location

    place.latitude = 12.353
    place.longitude = nil
    assert place.valid?
    assert_nil place.location
  end
end
