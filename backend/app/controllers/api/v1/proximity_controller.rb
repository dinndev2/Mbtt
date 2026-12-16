class Api::V1::ProximityController < ApplicationsController
  rescue_from ArgumentError, with: :invalid_parameter

  def nearby
    search = proximity_search
    type = params[:type].presence || "both"
    type = { "place" => "places", "terminal" => "terminals" }.fetch(type, type)
    unless %w[both places terminals].include?(type)
      raise ArgumentError, "type must be one of: both, place, terminal"
    end

    places = %w[both places].include?(type) ? search.nearby_places : []
    terminals = %w[both terminals].include?(type) ? search.nearby_terminals : []
    render json: {
      places: ProximitySerializer.places(places),
      terminals: ProximitySerializer.terminals(terminals)
    }
  end

  def nearest_terminals
    terminals = proximity_search.nearest_terminals(limit: params[:limit].presence || 5)
    render json: { terminals: ProximitySerializer.terminals(terminals) }
  end

  private

  def proximity_search
    ProximitySearch.new(
      latitude: params[:lat],
      longitude: params[:lon],
      radius_km: params[:radius_km].presence || 5,
      category: params[:category],
      vehicle: params[:vehicle]
    )
  end

  def invalid_parameter(error)
    render json: { error: error.message }, status: :unprocessable_entity
  end
end
