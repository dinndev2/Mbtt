# Be sure to restart your server when you modify this file.

# Avoid CORS issues when API is called from the frontend app.
# Handle Cross-Origin Resource Sharing (CORS) in order to accept cross-origin Ajax requests.

# Read more: https://github.com/cyu/rack-cors

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins "*"

    resource "/api/v1/bundles",
      headers: :any,
      methods: [:get],
      credentials: false,
      expose: ["ETag", "Cache-Control"]
  end

  allow do
    origins ENV.fetch("FRONTEND_ORIGIN", "http://localhost:5173")

    resource "/api/v1/sessions*",
      headers: :any,
      methods: [:get, :post, :delete, :options],
      credentials: true

    resource "/api/v1/places*",
      headers: :any,
      methods: [:get, :post, :put, :patch, :delete, :options],
      credentials: true,
      expose: ["ETag", "Cache-Control"]
  end
end
