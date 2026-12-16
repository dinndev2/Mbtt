require "test_helper"

class HealthControllerTest < ActionDispatch::IntegrationTest
  test "reports a successful database check after executing a query" do
    queries = []
    subscriber = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] if payload[:sql] == "SELECT 1"
    end

    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      get "/health"
    end

    assert_response :success
    assert_equal({ "status" => "ok", "database" => "ok" }, JSON.parse(response.body))
    assert_includes queries, "SELECT 1", "the endpoint must verify the database with a real query"
  end

  test "returns an unavailable status when the database connection cannot be established" do
    failure = -> { raise ActiveRecord::ConnectionNotEstablished, "database unavailable" }

    ActiveRecord::Base.stub(:connection, failure) do
      get "/health"
    end

    assert_response :service_unavailable
    assert_equal({ "status" => "error", "database" => "unavailable" }, JSON.parse(response.body))
  end
end
