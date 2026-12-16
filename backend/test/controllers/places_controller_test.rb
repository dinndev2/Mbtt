require "test_helper"

class PlacesControllerTest < ActionDispatch::IntegrationTest
  def setup
    @admin = User.create!(name: "Places admin", email: "places-admin@example.test", commuter_type: :admin,
                          password: "safe-test-password", password_confirmation: "safe-test-password")
    post "/api/v1/sessions", params: { email: @admin.email, password: "safe-test-password" }
  end

  test "index paginates with default metadata and a maximum page size" do
    3.times { |index| Place.create!(external_id: "P_PAGE_#{index}", name: "Page place #{index}") }

    get "/api/v1/places", params: { page: 1 }
    assert_response :success
    parsed = JSON.parse(response.body)
    assert_equal 1, parsed.dig("meta", "page")
    assert_equal 25, parsed.dig("meta", "per_page")
    assert_equal Place.count, parsed.dig("meta", "total_count")
    assert_equal (Place.count.to_f / 25).ceil, parsed.dig("meta", "total_pages")
    assert_equal "private", response.headers["Cache-Control"].split(",").first
    assert response.headers["ETag"].present?

    get "/api/v1/places", params: { per_page: 500 }
    assert_equal 100, JSON.parse(response.body).dig("meta", "per_page")
  end

  test "invalid pagination falls back safely and conditional reads return 304" do
    get "/api/v1/places", params: { page: "invalid", per_page: 0 }
    assert_response :success
    assert_equal 1, JSON.parse(response.body).dig("meta", "page")
    assert_equal 25, JSON.parse(response.body).dig("meta", "per_page")

    get "/api/v1/places", params: { page: "invalid", per_page: 0 },
        headers: { "If-None-Match" => response.headers["ETag"] }
    assert_response :not_modified
  end

  test "unauthenticated requests cannot read or change places" do
    reset_session
    get "/api/v1/places"
    assert_response :forbidden
    post "/api/v1/places", params: { place: { name: "No access" } }
    assert_response :forbidden
  end

  test "update and destroy remain available for authenticated admins" do
    place = Place.create!(external_id: "P_EDITABLE", name: "Before")

    patch "/api/v1/places/#{place.id}", params: { place: { name: "After" } }
    assert_response :success
    assert_equal "After", place.reload.name

    delete "/api/v1/places/#{place.id}"
    assert_response :no_content
    assert_not Place.exists?(place.id)
  end
end
