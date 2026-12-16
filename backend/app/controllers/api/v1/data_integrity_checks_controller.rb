class Api::V1::DataIntegrityChecksController < ApplicationsController
  before_action :check_if_authenticated_and_admin_response

  def index
    checker = DataIntegrityCheck.new
    render json: {
      findings: checker.findings,
      deferred_checks: DataIntegrityCheck::DEFERRED_CHECKS
    }, status: :ok
  end

  private

  def check_if_authenticated_and_admin_response
    return if check_if_authenticated_and_admin

    render json: { authenticated: false, error: "Un Authorized" }, status: :forbidden
  end
end
