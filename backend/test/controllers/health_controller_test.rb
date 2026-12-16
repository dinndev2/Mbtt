require "test_helper"

class HealthControllerTest < ActionDispatch::IntegrationTest
  test "health reports success only after checking the database" do
    connection = ActiveRecord::Base.connection
    select_value = connection.method(:select_value)
    statements = []

    connection.stub(:select_value, ->(sql) { statements << sql; select_value.call(sql) }) do
      get "/health"
    end

    assert_response :success
    assert_equal ["SELECT 1"], statements
    assert_equal({ "status" => "ok", "database" => "ok" }, JSON.parse(response.body))
  end

  test "health reports database failure with service unavailable" do
    connection = ActiveRecord::Base.connection
    connection.stub(:select_value, ->(_sql) { raise ActiveRecord::StatementInvalid, "database unavailable" }) do
      get "/health"
    end

    assert_response :service_unavailable
    assert_equal({ "status" => "error", "database" => "error" }, JSON.parse(response.body))
  end
end
