class Api::V1::ProximityController < ApplicationsController
  TYPES = %w[all place places stop stops terminal terminals].freeze

  def nearby
    inputs = search_inputs
    return unless inputs

    type = params[:type].to_s.presence&.downcase || "all"
    unless TYPES.include?(type)
      return render json: { error: "type must be one of: #{TYPES.join(', ')}" }, status: :unprocessable_content
    end

    search = ProximitySearch.new(
      **inputs,
      category: params[:category],
      vehicle: params[:vehicle]
    )
    places = type.in?(%w[all place places]) ? PlaceSerializer.many(search.places, proximity: true) : []
    terminals = type.in?(%w[all stop stops terminal terminals]) ? StopSerializer.many(search.terminals, proximity: true) : []
    render json: { places: places, terminals: terminals }, status: :ok
  end

  def nearest_terminals
    inputs = search_inputs
    return unless inputs

    limit = requested_limit
    return unless limit

    search = ProximitySearch.new(**inputs, limit: limit)
    render json: { terminals: StopSerializer.many(search.terminals, proximity: true) }, status: :ok
  end

  private

  def search_inputs
    latitude = numeric_parameter(:lat, :latitude)
    longitude = numeric_parameter(:lng, :longitude)
    unless latitude && longitude
      render json: { error: "lat and lng must be numeric coordinates" }, status: :unprocessable_content
      return
    end
    unless (-90..90).cover?(latitude)
      render json: { error: "latitude must be between -90 and 90" }, status: :unprocessable_content
      return
    end
    unless (-180..180).cover?(longitude)
      render json: { error: "longitude must be between -180 and 180" }, status: :unprocessable_content
      return
    end

    radius_key = %i[radius radius_meters].find { |key| params.key?(key) }
    radius = radius_key ? numeric_parameter(radius_key) : ProximitySearch::DEFAULT_RADIUS_METERS.to_f
    unless radius && radius.positive? && radius <= ProximitySearch::MAX_RADIUS_METERS
      render json: { error: "radius must be greater than 0 and no more than #{ProximitySearch::MAX_RADIUS_METERS} metres" },
             status: :unprocessable_content
      return
    end

    { latitude: latitude, longitude: longitude, radius_meters: radius }
  end

  def numeric_parameter(*keys)
    key = keys.find { |candidate| params.key?(candidate) }
    return if key.nil?

    value = Float(params[key], exception: false)
    value if value&.finite?
  end

  def requested_limit
    value = params.key?(:limit) ? Integer(params[:limit], exception: false) : ProximitySearch::DEFAULT_LIMIT
    return value if value&.positive? && value <= ProximitySearch::MAX_LIMIT

    render json: { error: "limit must be between 1 and #{ProximitySearch::MAX_LIMIT}" },
           status: :unprocessable_content
    nil
  end
end
