Rswag::Api.configure do |config|
  config.openapi_root = Rails.root.join("swagger").to_s
end

Rswag::Ui.configure do |config|
  config.swagger_endpoint "/api-docs/v1/swagger.yaml", "v1"
end
