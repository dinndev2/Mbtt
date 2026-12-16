require "test_helper"

class ProximitySearchModelTest < ActiveSupport::TestCase
  test "radius query uses ST_DWithin, returns ST_Distance, and can use the geography GiST index" do
    Place.create!(name: "Indexed beach", latitude: 12.371, longitude: 123.623, coord_status: "verified")
    search = ProximitySearch.new(latitude: 12.371, longitude: 123.622)
    sql = search.nearby_sql(radius_meters: 1_000)

    assert_match(/ST_DWithin/i, sql)
    assert_match(/ST_Distance/i, sql)

    ActiveRecord::Base.connection.execute("SET LOCAL enable_seqscan = off")
    plan = ActiveRecord::Base.connection.exec_query("EXPLAIN #{sql}").rows.flatten.join("\n")
    assert_match(/index_places_on_location/i, plan)
  end

  test "longitude then latitude create the geography point from scalar coordinates" do
    place = Place.create!(name: "Masbate point", latitude: 12.371, longitude: 123.623, coord_status: "verified")
    point = ActiveRecord::Base.connection.select_one(<<~SQL)
      SELECT ST_X(location::geometry) AS longitude, ST_Y(location::geometry) AS latitude
      FROM places WHERE id = #{place.id}
    SQL

    assert_in_delta 123.623, point.fetch("longitude").to_f, 0.000001
    assert_in_delta 12.371, point.fetch("latitude").to_f, 0.000001
  end
end
