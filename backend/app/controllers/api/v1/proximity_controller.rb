class Api::V1::ProximityController < ApplicationsController
  rescue_from ProximitySearch::InvalidInput, with: :render_invalid_input

  def nearby
    search = build_search
    results = search.nearby
    render json: {
      results: ProximityResultSerializer.many(results),
      meta: { radius_km: search.radius_km, limit: search.limit }
    }
  end

  def terminals
    search = build_search
    results = search.nearest_terminals
    render json: {
      terminals: ProximityResultSerializer.many(results),
      meta: { radius_km: search.radius_km, limit: search.limit }
    }
  end

  private

  def build_search
    ProximitySearch.new(
      latitude: params[:latitude],
      longitude: params[:longitude],
      radius_km: params[:radius_km],
      limit: params[:limit],
      category: params[:category],
      vehicle_type: params[:vehicle_type]
    )
  end

  def render_invalid_input(error)
    render json: { error: error.message }, status: :unprocessable_entity
  end
end
