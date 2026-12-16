require "test_helper"

class HealthControllerTest < ActionDispatch::IntegrationTest
  test "returns the exact healthy response after a database query" do
    get "/health"

    assert_response :success
    assert_equal({ "status" => "ok", "database" => "ok" }, JSON.parse(response.body))
  end

  test "database connection failure does not return success" do
    connection = ActiveRecord::Base.connection

    connection.stub(:select_value, ->(*) { raise ActiveRecord::ConnectionNotEstablished }) do
      get "/health"
    end

    assert_response :service_unavailable
    assert_equal({ "status" => "error", "database" => "unavailable" }, JSON.parse(response.body))
  end
end
