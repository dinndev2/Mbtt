ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
abort("The Rails environment is running in production mode!") if Rails.env.production?
require "spec_helper"
require "rspec/rails"
require "rswag/specs"

RSpec.configure do |config|
  config.fixture_path = Rails.root.join("test/fixtures")
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!
  config.openapi_format = :yaml
  config.openapi_specs = {
    "v1/swagger.yaml" => {
      openapi: "3.0.1",
      info: {
        title: "Masbate Transit API",
        version: "v1",
        description: "API for the Masbate province island network. Habal-habal are motorcycle rides, tricycles connect local terminals, pumpboats are small outrigger boats, and RoRo ferries carry vehicles and passengers. Availability and fares are research estimates, not live status."
      },
      servers: [{ url: "http://localhost:3000" }]
    }
  }
end
