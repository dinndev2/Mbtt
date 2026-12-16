Rack::Attack.cache.store = Rails.cache

Rack::Attack.throttle("api/v1/bundles/ip", limit: 60, period: 5.minutes) do |request|
  request.ip if request.get? && request.path == "/api/v1/bundles"
end

Rack::Attack.throttle("api/v1/places/ip", limit: 300, period: 5.minutes) do |request|
  request.ip if request.get? && request.path == "/api/v1/places"
end

Rack::Attack.throttled_responder = lambda do |request|
  retry_after = (request.env["rack.attack.match_data"] || {})[:period].to_i
  body = { error: { code: "rate_limited", message: "Rate limit exceeded. Try again later." } }
  [429, { "Content-Type" => "application/json", "Retry-After" => retry_after.to_s }, [body.to_json]]
end
