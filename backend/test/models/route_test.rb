require "test_helper"

class RouteTest < ActiveSupport::TestCase
  test "requires a short_name or a long_name" do
    route = Route.new(gtfs_id: "R_X", agency: agencies(:one), vihicle: vihicles(:one))

    assert_not route.valid?
    assert_includes route.errors[:base], "must have a short_name or a long_name"
  end

  test "name prefers the short_name" do
    assert_equal "Masbate City – Mobo", routes(:one).name

    routes(:one).short_name = "01"
    assert_equal "01", routes(:one).name
  end

  test "ferry routes carry GTFS route_type 4" do
    assert routes(:two).ferry?
    assert_equal 4, routes(:two).route_type_before_type_cast
  end

  test "fare leg scheduling route uses GTFS id as a stable tie-break" do
    fare_leg = FareLeg.create!(external_id: "ROUTE_TIE_BREAK_LEG", basis: "per_person", covers_pax: 1,
                               fare_kind: "ticket", confidence: "reported", schedule_kind: "unknown")
    [ [ "R_Z_ROUTE", routes(:one) ], [ "R_A_ROUTE", routes(:two) ] ].each do |gtfs_id, template|
      Route.create!(gtfs_id: gtfs_id, agency: template.agency, vihicle: template.vihicle,
                    long_name: "Route #{gtfs_id}", route_type: template.route_type,
                    schedule_confidence: "reported", fare_leg: fare_leg)
    end

    assert_equal "R_Z_ROUTE", fare_leg.scheduling_route.gtfs_id
  end
end
