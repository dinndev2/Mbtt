module Api
  module V1
    class ProximityController < ApplicationsController
      MAX_RADIUS_KM = 100.0
      DEFAULT_RADIUS_KM = 10.0
      DEFAULT_LIMIT = 20
      MAX_LIMIT = 100
      FILTER_PATTERN = /\A[a-z0-9][a-z0-9_-]{0,99}\z/i

      def nearby
        inputs = search_inputs
        return render_error(inputs[:error]) if inputs[:error]

        search = ProximitySearch.new(latitude: inputs[:latitude], longitude: inputs[:longitude])
        places = search.nearby_places(radius_km: inputs[:radius_km], limit: inputs[:limit],
                                      category: inputs[:category], vehicle_type: inputs[:vehicle_type])
        terminals = search.nearest_terminals(radius_km: inputs[:radius_km], limit: inputs[:limit],
                                             vehicle_type: inputs[:vehicle_type])

        render json: {
          places: ProximityResultSerializer.many(places, kind: :place),
          terminals: ProximityResultSerializer.many(terminals, kind: :terminal)
        }
      end

      def nearest_terminals
        inputs = search_inputs
        return render_error(inputs[:error]) if inputs[:error]

        results = ProximitySearch.new(latitude: inputs[:latitude], longitude: inputs[:longitude])
          .nearest_terminals(radius_km: inputs[:radius_km], limit: inputs[:limit],
                             vehicle_type: inputs[:vehicle_type])
        render json: { terminals: ProximityResultSerializer.many(results, kind: :terminal) }
      end

      private

      def search_inputs
        latitude = parse_number(:latitude)
        longitude = parse_number(:longitude)
        return { error: "latitude and longitude must be valid numbers" } if latitude.nil? || longitude.nil?
        return { error: "latitude must be between -90 and 90" } unless latitude.between?(-90, 90)
        return { error: "longitude must be between -180 and 180" } unless longitude.between?(-180, 180)

        radius_km = params[:radius_km].present? ? parse_number(:radius_km) : DEFAULT_RADIUS_KM
        return { error: "radius_km must be a positive number no greater than #{MAX_RADIUS_KM.to_i}" } if
          radius_km.nil? || radius_km <= 0 || radius_km > MAX_RADIUS_KM

        limit = parse_integer(:limit, DEFAULT_LIMIT)
        return { error: "limit must be an integer between 1 and #{MAX_LIMIT}" } if
          limit.nil? || limit < 1 || limit > MAX_LIMIT

        category = parse_filter(:category)
        return { error: "category must be a valid slug" } if category == :invalid
        vehicle_type = parse_filter(:vehicle_type)
        return { error: "vehicle_type must be a valid slug" } if vehicle_type == :invalid

        { latitude: latitude, longitude: longitude, radius_km: radius_km, limit: limit,
          category: category, vehicle_type: vehicle_type }
      end

      def parse_number(key)
        Float(params[key], exception: false)&.then { |number| number.finite? ? number : nil }
      end

      def parse_integer(key, default)
        return default unless params[key].present?

        Integer(params[key], 10, exception: false)
      end

      def parse_filter(key)
        value = params[key]
        return nil if value.blank?
        return :invalid unless value.is_a?(String) && value.match?(FILTER_PATTERN)

        value.downcase
      end

      def render_error(message)
        render json: { error: message }, status: :unprocessable_entity
      end
    end
  end
end
