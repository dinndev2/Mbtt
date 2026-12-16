class Api::V1::NearbyController < ApplicationsController
  def index
    coordinates = validated_coordinates
    return unless coordinates

    radius_km = numeric_param(:radius_km)
    return render_error("radius_km must be a number greater than 0 and no more than #{ProximitySearch::MAX_RADIUS_KM} km") unless radius_km&.positive? && radius_km <= ProximitySearch::MAX_RADIUS_KM

    category = params[:type].presence
    if category && !Category.exists?(slug: category)
      return render_error("type must match a known category")
    end

    vehicle_type = params[:vehicle_type].presence
    if vehicle_type && !Vihicle.exists?(slug: vehicle_type)
      return render_error("vehicle_type must match a known vehicle type")
    end

    search = ProximitySearch.new(**coordinates)
    places = search.nearby_places(radius_meters: radius_km * 1_000, type: category, vehicle_type: vehicle_type)
    terminals = category ? [] : search.nearby_terminals(radius_meters: radius_km * 1_000, vehicle_type: vehicle_type)

    results = places.map do |place|
      {
        id: place.id, type: "place", name: place.name,
        latitude: place.latitude&.to_f, longitude: place.longitude&.to_f,
        distance_meters: place.distance_meters.to_f
      }
    end
    results.concat(terminals.map do |stop|
      StopSerializer.one(stop, proximity: true).merge(type: "terminal")
    end)

    render json: { results: results.sort_by { |result| result.fetch(:distance_meters) } }, status: :ok
  end

  private

  def validated_coordinates
    latitude = numeric_param(:latitude)
    longitude = numeric_param(:longitude)
    return render_error("latitude must be between -90 and 90") unless latitude&.between?(-90, 90)
    return render_error("longitude must be between -180 and 180") unless longitude&.between?(-180, 180)

    { latitude: latitude, longitude: longitude }
  end

  def numeric_param(name)
    Float(params[name], exception: false)&.then { |number| number.finite? ? number : nil }
  end

  def render_error(message)
    render json: { error: message }, status: :unprocessable_content
  end
end
