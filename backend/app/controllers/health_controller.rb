class HealthController < ActionController::API
  def show
    ActiveRecord::Base.connection.select_value("SELECT 1")
    render json: { status: "ok", database: "ok" }, status: :ok
  rescue ActiveRecord::ActiveRecordError
    render json: { status: "error", database: "error" }, status: :service_unavailable
  end
end
