require "test_helper"
require "stringio"
require "zlib"

class SnapshotsControllerTest < ActionDispatch::IntegrationTest
  def setup
    @category = Category.create!(name: "Snapshot category", slug: "snapshot-category", description: "A category")
    @island = Island.create!(name: "Snapshot island", description: "An island")
    @stop = Stop.create!(gtfs_id: "SNAPSHOT_STOP", name: "Snapshot pier", island: "Snapshot island")
    @place = Place.create!(external_id: "SNAPSHOT_PLACE", name: "Visible place", island: "Snapshot island",
                           prominence_tier: "documented", stop: @stop)
    PlaceCategory.create!(place: @place, category: @category)
    Place.create!(external_id: "SNAPSHOT_HIDDEN", name: "Unverified place", prominence_tier: Place::UNVERIFIED_TIER)
    Vihicle.create!(name: "Unlinked snapshot mode", slug: "unlinked-snapshot-mode", route_type: "road")
    Advisory.create!(external_id: "SNAPSHOT_ADVISORY", scope: "province", kind: "cash", severity: "info",
                     headline: "Bring cash", confidence: "unknown")
  end

  test "snapshot serializes public data consistently and excludes unverified places" do
    Place.create!(external_id: "SNAPSHOT_PLACE_A", name: "Another visible place", prominence_tier: "sparse")
    public_place_image = Image.create!(imageable: @place, seq: 1, local_path: "/photos/public-place.jpg",
                                       license: "CC BY-SA 4.0", attribution: "Photographer")
    hidden_place_image = Image.create!(imageable: @place, seq: 2, local_path: "/photos/unverified-place.jpg",
                                       license: "unverified")
    public_stop_image = Image.create!(imageable: @stop, seq: 1, local_path: "/photos/public-stop.jpg",
                                      license: "CC BY-SA 4.0", attribution: "Photographer")
    hidden_stop_image = Image.create!(imageable: @stop, seq: 2, local_path: "/photos/unverified-stop.jpg",
                                     license: "unverified")

    get api_v1_snapshot_url

    assert_response :success
    snapshot = response.parsed_body
    assert_equal %w[categories places islands stops advisories vihicles meta version generated_at], snapshot.keys
    expected_vihicles = Vihicle.all.sort_by { |vihicle| [ vihicle.name.downcase, vihicle.id ] }.map do |vihicle|
      { "id" => vihicle.id, "name" => vihicle.name, "route_type" => vihicle.route_type }
    end
    assert_equal expected_vihicles, snapshot.fetch("vihicles")
    assert_includes snapshot.fetch("vihicles").map { |vihicle| vihicle.fetch("name") }, "Unlinked snapshot mode"
    snapshot_places = snapshot.fetch("places").select { |place| place.fetch("external_id").to_s.start_with?("SNAPSHOT_PLACE") }
    assert_equal [ "Another visible place", "Visible place" ], snapshot_places.map { |place| place.fetch("name") }
    assert_not_includes snapshot.fetch("places").map { |place| place.fetch("external_id") }, "SNAPSHOT_HIDDEN"
    serialized_place = snapshot.fetch("places").find { |place| place.fetch("external_id") == "SNAPSHOT_PLACE" }
    assert_equal [ "Snapshot category" ], serialized_place.fetch("categories").map { |category| category.fetch("name") }
    assert_equal "SNAPSHOT_STOP", serialized_place.fetch("stop").fetch("gtfs_id")
    assert_equal "documented", serialized_place.dig("prominence", "tier")
    assert_includes serialized_place.fetch("images").map { |image| image.fetch("id") }, public_place_image.id
    assert_not_includes serialized_place.fetch("images").map { |image| image.fetch("id") }, hidden_place_image.id
    public_photo = serialized_place.fetch("images").find do |image|
      image.fetch("id") == public_place_image.id
    end
    photo_url = public_photo.fetch("url")
    assert_equal "/photos/public-place.jpg", photo_url
    assert_equal "Snapshot island", snapshot.fetch("islands").find { |island| island.fetch("name") == "Snapshot island" }.fetch("name")
    serialized_stop = snapshot.fetch("stops").find { |stop| stop.fetch("gtfs_id") == "SNAPSHOT_STOP" }
    assert serialized_stop
    assert_includes serialized_stop.fetch("images").map { |image| image.fetch("id") }, public_stop_image.id
    assert_not_includes serialized_stop.fetch("images").map { |image| image.fetch("id") }, hidden_stop_image.id
    assert_equal "Bring cash", snapshot.fetch("advisories").find { |advisory| advisory.fetch("id") == "SNAPSHOT_ADVISORY" }.fetch("headline")
    assert_kind_of String, snapshot.fetch("generated_at")
    assert_kind_of String, snapshot.fetch("version")

    get api_v1_snapshot_url

    repeated_place = response.parsed_body.fetch("places").find { |place| place.fetch("external_id") == "SNAPSHOT_PLACE" }
    repeated_photo = repeated_place.fetch("images").find do |image|
      image.fetch("id") == public_place_image.id
    end
    repeated_photo_url = repeated_photo.fetch("url")
    assert_equal photo_url, repeated_photo_url
  end

  test "version remains stable while content is unchanged and changes for updates to included models" do
    with_memory_cache do
      first_version = get_snapshot_version
      assert_equal first_version, get_snapshot_version

      Rails.cache.clear
      assert_equal first_version, get_snapshot_version, "a fresh build must hash content, not generated_at"

      @category.update!(description: "Updated category")
      category_version = get_snapshot_version
      assert_not_equal first_version, category_version

      @island.update!(description: "Updated island")
      assert_not_equal category_version, get_snapshot_version
    end
  end

  test "same-label nested fees have deterministic order" do
    destination = Stop.create!(gtfs_id: "SNAPSHOT_DESTINATION", name: "Destination pier", island: "Snapshot island")
    leg = FareLeg.create!(external_id: "SNAPSHOT_LEG", from_stop: @stop, to_stop: destination,
                          amount_min_php: 100, amount_max_php: 100, basis: "per_person", covers_pax: 1,
                          fare_kind: "ticket", confidence: "reported", schedule_kind: "unknown")
    PlaceAccessLeg.create!(place: @place, fare_leg: leg, option: "A", seq: 1)
    PlaceFee.create!(place: @place, external_id: "SNAPSHOT_FEE_HIGH", label: "Dock fee",
                     amount_min_php: 20, amount_max_php: 20, basis: "per_person")
    PlaceFee.create!(place: @place, external_id: "SNAPSHOT_FEE_LOW", label: "Dock fee",
                     amount_min_php: 10, amount_max_php: 10, basis: "per_person")

    get api_v1_snapshot_url

    serialized_place = response.parsed_body.fetch("places").find { |place| place.fetch("external_id") == "SNAPSHOT_PLACE" }
    fees = serialized_place.fetch("fare_estimates").first.fetch("fees")
    assert_equal [ 10.0, 20.0 ], fees.map { |fee| fee.fetch("amount_min_php") }
  end

  test "same-sequence fare options serialize in a stable order" do
    destination = Stop.create!(gtfs_id: "SNAPSHOT_DESTINATION", name: "Destination pier", island: "Snapshot island")
    leg_b = FareLeg.create!(external_id: "SNAPSHOT_LEG_B", from_stop: @stop, to_stop: destination,
                            amount_min_php: 100, amount_max_php: 100, basis: "per_person", covers_pax: 1,
                            fare_kind: "ticket", confidence: "reported", schedule_kind: "unknown")
    leg_a = FareLeg.create!(external_id: "SNAPSHOT_LEG_A", from_stop: @stop, to_stop: destination,
                            amount_min_php: 200, amount_max_php: 200, basis: "per_person", covers_pax: 1,
                            fare_kind: "ticket", confidence: "reported", schedule_kind: "unknown")
    PlaceAccessLeg.create!(place: @place, fare_leg: leg_b, option: "B", seq: 1)
    PlaceAccessLeg.create!(place: @place, fare_leg: leg_a, option: "A", seq: 1)

    get api_v1_snapshot_url

    serialized_place = response.parsed_body.fetch("places").find { |place| place.fetch("external_id") == "SNAPSHOT_PLACE" }
    estimates = serialized_place.fetch("fare_estimates")
    assert_equal [ [ "SNAPSHOT_LEG_A" ], [ "SNAPSHOT_LEG_B" ] ],
      estimates.map { |estimate| estimate.fetch("legs").map { |leg| leg.fetch("id") } }
  end

  test "matching entity tag returns an empty not modified response" do
    get api_v1_snapshot_url
    etag = response.headers.fetch("ETag")

    get api_v1_snapshot_url, headers: { "If-None-Match" => etag }

    assert_response :not_modified
    assert_empty response.body
    assert_equal "Accept-Encoding", response.headers["Vary"]

    get api_v1_snapshot_url, headers: { "If-None-Match" => "W/#{etag}" }

    assert_response :not_modified
    assert_empty response.body

    get api_v1_snapshot_url, headers: { "If-None-Match" => "*" }

    assert_response :not_modified
    assert_empty response.body
  end

  test "snapshot response is gzip encoded when requested" do
    with_memory_cache do
      get api_v1_snapshot_url, headers: { "Accept-Encoding" => "gzip" }

      assert_response :success
      assert_equal "gzip", response.headers["Content-Encoding"]
      decoded = Zlib::GzipReader.new(StringIO.new(response.body)).read
      assert_equal "Accept-Encoding", response.headers["Vary"]
      compressed_snapshot = JSON.parse(decoded)

      get api_v1_snapshot_url

      assert_equal response.parsed_body, compressed_snapshot
    end
  end

  test "gzip is not selected when its quality is zero" do
    get api_v1_snapshot_url, headers: { "Accept-Encoding" => "gzip;q=0, *;q=1" }

    assert_response :success
    assert_nil response.headers["Content-Encoding"]
    assert_equal "Accept-Encoding", response.headers["Vary"]
  end

  test "gzip respects a positive explicit quality value over the wildcard" do
    get api_v1_snapshot_url, headers: { "Accept-Encoding" => "gzip;q=0.5, *;q=0" }

    assert_response :success
    assert_equal "gzip", response.headers["Content-Encoding"]
    assert_equal "Accept-Encoding", response.headers["Vary"]
    assert JSON.parse(Zlib::GzipReader.new(StringIO.new(response.body)).read).key?("version")
  end

  test "gzip is not selected for a malformed explicit quality value" do
    get api_v1_snapshot_url, headers: { "Accept-Encoding" => "gzip;q =invalid" }

    assert_response :success
    assert_nil response.headers["Content-Encoding"]
    assert_equal "Accept-Encoding", response.headers["Vary"]
  end

  test "version endpoint reports the current content hash and generated time" do
    with_memory_cache do
      get api_v1_snapshot_url
      snapshot = response.parsed_body

      get api_v1_snapshot_version_url

      assert_response :success
      version = response.parsed_body
      assert_equal snapshot.fetch("version"), version.fetch("version")
      assert_equal snapshot.fetch("generated_at"), version.fetch("generated_at")
      assert_nothing_raised { Time.iso8601(version.fetch("generated_at")) }
    end
  end

  private

  def get_snapshot_version
    get api_v1_snapshot_version_url
    assert_response :success
    response.parsed_body.fetch("version")
  end

  def with_memory_cache
    cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    yield
  ensure
    Rails.cache = cache
  end
end
