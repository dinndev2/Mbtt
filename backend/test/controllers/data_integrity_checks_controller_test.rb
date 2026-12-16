require "test_helper"

class DataIntegrityChecksControllerTest < ActionDispatch::IntegrationTest
  test "unauthenticated users cannot read integrity findings" do
    get api_v1_data_integrity_checks_url

    assert_response :forbidden
  end

  test "authenticated non-admin users cannot read integrity findings" do
    sign_in_as("traveller@example.test", "traveller")

    get api_v1_data_integrity_checks_url

    assert_response :forbidden
  end

  test "admins receive named findings with severity, records, and actions" do
    Place.create!(name: "Admin worklist cove", island: "Masbate", external_id: "T_ADMIN_GAP")
    Place.create!(name: "Swapped coordinate cove", island: "Masbate", latitude: 123.8, longitude: 12.1,
                  external_id: "T_ADMIN_SWAPPED")
    terminal = Stop.create!(gtfs_id: "T_ADMIN_TERMINAL", name: "Admin terminal", role: "terminal")
    gateway = Stop.create!(gtfs_id: "T_ADMIN_GATEWAY", name: "Admin gateway", role: "gateway")
    Stop.create!(gtfs_id: "T_ADMIN_JUMP_OFF", name: "Admin jump-off", role: "jump_off")
    applicable_route = integrity_route("T_ADMIN_ZONE_FARE")
    missing_fare_route = integrity_route("T_ADMIN_NO_FARE")
    fare = Fare.create!(gtfs_id: "T_ADMIN_ZONE_FARE_RULE", price: 25)
    FareRule.create!(fare: fare, origin_zone: "ADMIN_ORIGIN", destination_zone: "ADMIN_DESTINATION")
    create_trip_with_zones(applicable_route, %w[ADMIN_ORIGIN ADMIN_DESTINATION])
    sign_in_as("admin@example.test", "admin")

    get api_v1_data_integrity_checks_url

    assert_response :success
    payload = response.parsed_body
    finding = payload.fetch("findings").find { |item| item["check"] == "place_coordinates_missing" }
    assert_equal "warning", finding["severity"]
    assert_equal "Add or verify the place coordinates using a field survey or a credited local source.", finding["description"]
    assert_includes finding["records"], { "id" => Place.find_by!(external_id: "T_ADMIN_GAP").id,
                                            "label" => "Admin worklist cove (T_ADMIN_GAP)" }
    swapped_finding = payload.fetch("findings").find do |item|
      item["check"] == "masbate_coordinate_outside_bounds" && item["severity"] == "error"
    end
    assert_equal "Latitude and longitude appear swapped: confirm their order against the original source or a field survey.",
                 swapped_finding.fetch("description")
    assert_includes swapped_finding.fetch("records"), {
      "id" => Place.find_by!(external_id: "T_ADMIN_SWAPPED").id,
      "label" => "Swapped coordinate cove (T_ADMIN_SWAPPED)"
    }
    photo_finding = payload.fetch("findings").find { |item| item["check"] == "terminal_photo_missing" }
    assert_equal "warning", photo_finding.fetch("severity")
    assert_includes photo_finding.fetch("records").map { |record| record.fetch("id") }, terminal.id
    assert_includes photo_finding.fetch("records").map { |record| record.fetch("id") }, gateway.id
    refute_includes photo_finding.fetch("records").map { |record| record.fetch("id") },
                    Stop.find_by!(gtfs_id: "T_ADMIN_JUMP_OFF").id
    fare_finding = payload.fetch("findings").find { |item| item["check"] == "route_fare_missing" }
    assert_equal "warning", fare_finding.fetch("severity")
    assert_includes fare_finding.fetch("records"), { "id" => missing_fare_route.id,
                                                        "label" => "Route T_ADMIN_NO_FARE (T_ADMIN_NO_FARE)" }
    refute_includes fare_finding.fetch("records").map { |record| record.fetch("id") }, applicable_route.id
    deferred_fare_check = payload.fetch("deferred_checks").find do |item|
      item["check"] == "passenger_class_fare_coverage"
    end
    assert_match(/no passenger-class field/i, deferred_fare_check.fetch("reason"))
  end

  test "admins receive an explicit empty findings list when the report is clear" do
    sign_in_as("admin@example.test", "admin")
    checker = Struct.new(:findings).new([])

    DataIntegrityCheck.stub(:new, checker) do
      get api_v1_data_integrity_checks_url
    end

    assert_response :success
    payload = response.parsed_body
    assert_equal [], payload.fetch("findings")
    assert_match(/no passenger-class field/i,
                 payload.fetch("deferred_checks").find { |item| item["check"] == "passenger_class_fare_coverage" }.fetch("reason"))
  end

  private

  def integrity_route(gtfs_id)
    agency = Agency.create!(gtfs_id: "AGENCY_#{gtfs_id}", name: "Admin integrity agency", timezone: "Asia/Manila")
    vehicle = Vihicle.create!(name: "Admin integrity vehicle")
    Route.create!(gtfs_id: gtfs_id, agency: agency, vihicle: vehicle, short_name: "Route #{gtfs_id}")
  end

  def create_trip_with_zones(route, zones)
    service = Service.create!(gtfs_id: "SERVICE_#{route.gtfs_id}", start_date: Date.current,
                              end_date: Date.current + 1.day)
    trip = Trip.create!(gtfs_id: "TRIP_#{route.gtfs_id}", route: route, service: service)
    zones.each_with_index do |zone, index|
      stop = Stop.create!(gtfs_id: "STOP_#{route.gtfs_id}_#{index}", name: "Stop #{index}", zone_id: zone)
      StopTime.create!(trip: trip, stop: stop, stop_sequence: index + 1)
    end
  end

  def sign_in_as(email, password)
    user = User.create!(email: email, password: password, name: "Test user",
                        commuter_type: email.start_with?("admin") ? :admin : :traveller)
    post api_v1_sessions_url, params: { email: user.email, password: password }, as: :json
    assert_response :success
  end
end
