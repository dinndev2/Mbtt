class Api::V1::TerminalsController < ApplicationsController
  def nearest
    latitude = numeric_param(:latitude)
    longitude = numeric_param(:longitude)
    return render_error("latitude must be between -90 and 90") unless latitude&.between?(-90, 90)
    return render_error("longitude must be between -180 and 180") unless longitude&.between?(-180, 180)

    limit = params[:limit].present? ? Integer(params[:limit], exception: false) : 20
    return render_error("limit must be between 1 and #{ProximitySearch::MAX_TERMINALS}") unless limit&.between?(1, ProximitySearch::MAX_TERMINALS)

    vehicle_type = params[:vehicle_type].presence
    if vehicle_type && !Vihicle.exists?(slug: vehicle_type)
      return render_error("vehicle_type must match a known vehicle type")
    end

    terminals = ProximitySearch.new(latitude: latitude, longitude: longitude)
      .nearest_terminals(vehicle_type: vehicle_type, limit: limit)

    render json: {
      terminals: terminals.map { |terminal| StopSerializer.one(terminal, proximity: true) }
    }, status: :ok
  end

  private

  def numeric_param(name)
    Float(params[name], exception: false)&.then { |number| number.finite? ? number : nil }
  end

  def render_error(message)
    render json: { error: message }, status: :unprocessable_content
  end
end
