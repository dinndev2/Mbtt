require "test_helper"

class PublicApiSecurityTest < ActionDispatch::IntegrationTest
  test "the admin API allows only the configured credentialed frontend origin" do
    allowed_origin = ENV.fetch("FRONTEND_ORIGIN", "http://localhost:5173")
    get "/api/v1/places", headers: { "Origin" => "https://attacker.example" }
    assert_nil response.headers["Access-Control-Allow-Origin"]

    get "/api/v1/places", headers: { "Origin" => allowed_origin }
    assert_equal allowed_origin, response.headers["Access-Control-Allow-Origin"]
    assert_equal "true", response.headers["Access-Control-Allow-Credentials"]
  end

  test "bundle snapshots are throttled with retry metadata and a stable error contract" do
    Rack::Attack.cache.store.clear
    60.times { get "/api/v1/bundles" }

    get "/api/v1/bundles"

    assert_response :too_many_requests
    assert response.headers["Retry-After"].to_i.positive?
    assert_equal({ "error" => { "code" => "rate_limited", "message" => "Rate limit exceeded. Try again later." } },
                 JSON.parse(response.body))
  ensure
    Rack::Attack.cache.store.clear
  end

  test "Sentry events omit request and user details and default PII is disabled" do
    event = Struct.new(:request, :user).new({ "cookies" => "secret", "data" => { "password" => "secret" } },
                                           { "email" => "private@example.test", "ip_address" => "127.0.0.1" })

    scrubbed = Sentry.configuration.before_send.call(event, {})

    assert_same event, scrubbed
    assert_nil scrubbed.request
    assert_nil scrubbed.user
    assert_equal false, Sentry.configuration.send_default_pii
  end
end
