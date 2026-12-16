module Api
  module V1
    class ProximityController < ApplicationController
      class InvalidSearch < StandardError; end

      def nearby
        search = ProximitySearch.new(**search_options(default_limit: 20, filters: true))
        results = search.nearby.map do |record|
          if record.is_a?(Place)
            PlaceSerializer.one(record).merge(type: "place")
          else
            StopSerializer.one(record, proximity: true).merge(type: "terminal")
          end
        end
        render json: { results: results }
      rescue InvalidSearch => error
        render json: { error: error.message }, status: :unprocessable_content
      end

      def nearest_terminals
        search = ProximitySearch.new(**search_options(default_limit: 5))
        terminals = search.nearest_terminals.map do |stop|
          StopSerializer.one(stop, proximity: true)
        end
        render json: { terminals: terminals }
      rescue InvalidSearch => error
        render json: { error: error.message }, status: :unprocessable_content
      end

      private

      def search_options(default_limit:, filters: false)
        latitude = numeric_parameter(:latitude)
        longitude = numeric_parameter(:longitude)
        raise InvalidSearch, "latitude must be between -90 and 90" unless latitude.between?(-90, 90)
        raise InvalidSearch, "longitude must be between -180 and 180" unless longitude.between?(-180, 180)

        radius = numeric_parameter(:radius_km, default: 5.0)
        raise InvalidSearch, "radius_km must be greater than 0 and at most 50" unless radius.positive? && radius <= 50

        limit = integer_parameter(:limit, default: default_limit)
        raise InvalidSearch, "limit must be between 1 and 100" unless limit&.between?(1, 100)

        options = { latitude: latitude, longitude: longitude, radius_km: radius, limit: limit }
        if filters
          type = params[:type].presence || "all"
          raise InvalidSearch, "type must be one of: all, place, terminal" unless %w[all place terminal].include?(type)

          category = optional_filter(:category, Category)
          vehicle_type = optional_filter(:vehicle_type, Vihicle)
          options.merge!(type: type, category: category, vehicle_type: vehicle_type)
        end
        options
      end

      def numeric_parameter(key, default: nil)
        raw = params[key]
        return default if raw.blank? && !default.nil?
        raise InvalidSearch, "#{key} must be a finite number" if raw.blank?

        value = Float(raw, exception: false)
        raise InvalidSearch, "#{key} must be a finite number" unless value&.finite?

        value
      end

      def integer_parameter(key, default:)
        raw = params[key]
        return default if raw.blank?

        Integer(raw, 10, exception: false)
      end

      def optional_filter(key, model)
        return nil if params[key].blank?

        slug = params[key].to_s
        raise InvalidSearch, "unknown #{key}: #{slug}" unless model.exists?(slug: slug)

        slug
      end
    end
  end
end
