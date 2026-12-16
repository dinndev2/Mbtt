require "rails_helper"

RSpec.describe "Places API", type: :request do
  before do
    User.create!(name: "API admin", email: "api-admin@example.test", commuter_type: :admin,
                 password: "safe-test-password", password_confirmation: "safe-test-password")
    post "/api/v1/sessions", params: { email: "api-admin@example.test", password: "safe-test-password" }
  end
  let(:place) { { place: { name: "Rswag test place" } } }
  let(:id) { Place.create!(external_id: "RSWAG_PLACE", name: "Rswag test place").id }

  path "/api/v1/places" do
    get "Lists the authenticated, paginated places collection" do
      tags "Places"
      produces "application/json"
      parameter name: :page, in: :query, type: :integer, required: false, description: "One-based page, default 1"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 25, maximum 100"
      response "200", "places and pagination metadata" do
        header name: "ETag", schema: { type: :string }
        header name: "Cache-Control", schema: { type: :string, example: "private, max-age=60" }
        schema type: :object, required: %w[places meta], properties: {
          places: { type: :array, items: { type: :object } },
          meta: { type: :object, required: %w[page per_page total_pages total_count], properties: {
            page: { type: :integer }, per_page: { type: :integer }, total_pages: { type: :integer }, total_count: { type: :integer }
          } }
        }
        run_test!
      end
      response "304", "place page is unchanged" do
        header name: "ETag", schema: { type: :string }
      end
      response "403", "admin authentication required" do
        schema type: :object, required: %w[authenticated error], properties: {
          authenticated: { type: :boolean }, error: { type: :string }
        }
      end
      response "429", "per-IP places read limit exceeded" do
        header name: "Retry-After", schema: { type: :integer }
        schema type: :object, required: ["error"], properties: {
          error: { type: :object, required: %w[code message], properties: {
            code: { type: :string, example: "rate_limited" }, message: { type: :string }
          } }
        }
      end
    end

    post "Creates a place" do
      tags "Places"
      consumes "application/json"
      parameter name: :place, in: :body, schema: { type: :object, properties: { place: { type: :object, properties: { name: { type: :string } } } } }
      response "200", "place created" do
        schema type: :object, required: ["place"], properties: { place: { type: :object } }
        run_test!
      end
      response "403", "admin authentication required" do
        schema type: :object, required: %w[authenticated error], properties: { authenticated: { type: :boolean }, error: { type: :string } }
      end
      response "422", "place validation failed" do
        schema type: :object, required: ["error"], properties: { error: { type: :array, items: { type: :string } } }
      end
    end
  end

  path "/api/v1/places/{id}" do
    parameter name: :id, in: :path, type: :integer, required: true
    patch "Updates a place" do
      tags "Places"
      consumes "application/json"
      parameter name: :place, in: :body, schema: { type: :object, properties: { place: { type: :object, properties: { name: { type: :string } } } } }
      response "200", "place updated" do
        schema type: :object, required: ["place"], properties: { place: { type: :object } }
        run_test!
      end
      response "403", "admin authentication required" do
        schema type: :object, required: %w[authenticated error], properties: { authenticated: { type: :boolean }, error: { type: :string } }
      end
      response "422", "place validation failed" do
        schema type: :object, required: ["error"], properties: { error: { type: :array, items: { type: :string } } }
      end
    end
    put "Updates a place" do
      tags "Places"
      consumes "application/json"
      parameter name: :place, in: :body, schema: { type: :object, properties: { place: { type: :object, properties: { name: { type: :string } } } } }
      response "200", "place updated" do
        schema type: :object, required: ["place"], properties: { place: { type: :object } }
        run_test!
      end
    end
    delete "Deletes a non-original place" do
      tags "Places"
      response "204", "place deleted" do
        run_test!
      end
      response "403", "admin authentication required" do
        schema type: :object, required: %w[authenticated error], properties: { authenticated: { type: :boolean }, error: { type: :string } }
      end
    end
  end
end
