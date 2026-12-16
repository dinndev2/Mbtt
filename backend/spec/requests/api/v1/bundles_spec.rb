require "rails_helper"

RSpec.describe "Bundles API", type: :request do
  path "/api/v1/bundles" do
    get "Returns the complete cacheable offline snapshot" do
      tags "Bundles"
      produces "application/json"
      parameter name: :from, in: :query, type: :string, required: false, description: "Traveller's origin island"
      parameter name: :island, in: :query, type: :string, required: false, description: "Optional destination island filter"
      parameter name: :pax, in: :query, type: :integer, required: false, description: "Party size, clamped to 1 through 20"

      response "200", "complete snapshot" do
        header name: "ETag", schema: { type: :string }
        header name: "Cache-Control", schema: { type: :string, example: "public, max-age=300" }
        schema type: :object, required: %w[categories places islands stops advisories meta], properties: {
          categories: { type: :array, items: { type: :object } },
          places: { type: :array, items: { type: :object } },
          islands: { type: :array, items: { type: :object } },
          stops: { type: :array, items: { type: :object } },
          advisories: { type: :array, items: { type: :object } },
          meta: { type: :object, properties: { pax: { type: :integer }, currency: { type: :string } } }
        }
        run_test!
      end
      response "304", "snapshot is unchanged" do
        header name: "ETag", schema: { type: :string }
      end
      response "429", "per-IP snapshot limit exceeded" do
        header name: "Retry-After", schema: { type: :integer }
        schema type: :object, required: ["error"], properties: {
          error: { type: :object, required: %w[code message], properties: {
            code: { type: :string, example: "rate_limited" }, message: { type: :string }
          } }
        }
      end
    end
  end
end
