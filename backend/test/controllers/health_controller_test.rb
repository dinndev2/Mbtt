require "test_helper"

class HealthControllerTest < ActionDispatch::IntegrationTest
  test "reports success after checking the database" do
    get "/health"

    assert_response :success
    assert_equal({ "status" => "ok", "database" => "ok" }, JSON.parse(response.body))
  end

  test "reports service unavailable when the database query fails" do
    connection = Object.new
    connection.define_singleton_method(:select_value) do |*|
      raise ActiveRecord::StatementInvalid, "database unavailable"
    end

    ActiveRecord::Base.stub(:connection, connection) do
      get "/health"
    end

    assert_response :service_unavailable
    assert_equal({ "status" => "error", "database" => "error" }, JSON.parse(response.body))
  end
end
