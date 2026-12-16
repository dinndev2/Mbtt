require "rails_helper"

RSpec.describe "Sessions API", type: :request do
  path "/api/v1/sessions" do
    post "Creates an authenticated session" do
      tags "Sessions"
      consumes "application/json"
      parameter name: :credentials, in: :body, schema: { type: :object, required: %w[email password], properties: { email: { type: :string }, password: { type: :string, format: :password } } }
      response "200", "session created" do
        schema type: :object, required: %w[id email name], properties: {
          id: { type: :integer }, email: { type: :string }, name: { type: :string }
        }
        let(:credentials) { { email: "sessions@example.test", password: "safe-test-password" } }
        before do
          User.create!(name: "Sessions test", email: "sessions@example.test", commuter_type: :admin,
                       password: "safe-test-password", password_confirmation: "safe-test-password")
        end
        run_test!
      end
      response "401", "invalid credentials" do
        schema type: :object, required: ["error"], properties: { error: { type: :string } }
        let(:credentials) { { email: "missing@example.test", password: "invalid" } }
        run_test!
      end
    end
  end

  path "/api/v1/sessions/show" do
    get "Shows the current session" do
      tags "Sessions"
      response "200", "authenticated session" do
        schema type: :object, required: %w[id email name], properties: {
          id: { type: :integer }, email: { type: :string }, name: { type: :string }
        }
        before do
          User.create!(name: "Sessions show", email: "show@example.test", commuter_type: :admin,
                       password: "safe-test-password", password_confirmation: "safe-test-password")
          post "/api/v1/sessions", params: { email: "show@example.test", password: "safe-test-password" }
        end
        run_test!
      end
      response "401", "no active session" do
        run_test!
      end
    end
  end

  path "/api/v1/sessions/destroy" do
    delete "Destroys the current session" do
      tags "Sessions"
      response "204", "session destroyed" do
        run_test!
      end
    end
  end
end
