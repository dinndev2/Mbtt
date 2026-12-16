class ProximitySearch
  MAX_RADIUS_KM = 50.0
  MAX_RESULTS = 50
  DEFAULT_RADIUS_KM = 10.0
  DEFAULT_LIMIT = 20

  Result = Struct.new(:record, :type, :distance_meters, keyword_init: true)

  class InvalidInput < StandardError; end

  def self.point_from_coordinates(longitude, latitude)
    longitude = Float(longitude)
    latitude = Float(latitude)
    return unless longitude.finite? && latitude.finite? && longitude.between?(-180, 180) && latitude.between?(-90, 90)

    RGeo::Geographic.spherical_factory(srid: 4326).point(longitude, latitude)
  rescue ArgumentError, TypeError
    nil
  end

  attr_reader :latitude, :longitude, :radius_km, :limit, :category, :vehicle_type

  def initialize(latitude:, longitude:, radius_km: nil, limit: nil, category: nil, vehicle_type: nil)
    @latitude = coordinate(latitude, "latitude", -90.0, 90.0)
    @longitude = coordinate(longitude, "longitude", -180.0, 180.0)
    @radius_km = positive_number(radius_km.presence || DEFAULT_RADIUS_KM, "radius_km")
    if @radius_km > MAX_RADIUS_KM
      raise InvalidInput, "radius_km must be at most #{MAX_RADIUS_KM.to_i}"
    end

    @limit = positive_integer(limit.presence || DEFAULT_LIMIT)
    @limit = [@limit, MAX_RESULTS].min
    @category = category.presence
    @vehicle_type = vehicle_type.presence
  end

  def nearby
    results = nearby_places + nearby_terminals
    results.sort_by(&:distance_meters).first(limit)
  end

  def nearest_terminals
    results = query(Stop.terminals, "stops", :terminal, max_results: limit)
    Stop.preload_operating_hours!(results.map(&:record))
    results
  end

  private

  def nearby_places
    scope = Place.all
    if category
      scope = scope.joins(:categories).where(
        "LOWER(categories.slug) = :filter OR LOWER(categories.name) = :filter",
        filter: category.downcase
      )
    end
    if vehicle_type
      scope = scope.joins(:vihicles).where(
        "LOWER(vihicles.slug) = :filter OR LOWER(vihicles.name) = :filter",
        filter: vehicle_type.downcase
      )
    end
    query(scope.distinct, "places", :place, max_results: limit)
  end

  def nearby_terminals
    results = query(Stop.terminals, "stops", :terminal, max_results: limit)
    Stop.preload_operating_hours!(results.map(&:record))
    results
  end

  def query(scope, table, type = :terminal, max_results: nil)
    table_name = table.to_s
    origin = "ST_SetSRID(ST_MakePoint(#{quoted(longitude)}, #{quoted(latitude)}), 4326)::geography"
    distance = "ST_Distance(#{table_name}.location, #{origin})"
    relation = scope
      .where("ST_DWithin(#{table_name}.location, #{origin}, ?)", radius_km * 1000)
      .select("#{table_name}.*, #{distance} AS distance_meters")
      .order(Arel.sql("distance_meters ASC"))
    relation = relation.limit(max_results) if max_results
    relation
      .map do |record|
        Result.new(record: record, type: type.to_s, distance_meters: record.distance_meters.to_f)
      end
  end

  def quoted(value)
    ActiveRecord::Base.connection.quote(value)
  end

  def coordinate(value, name, minimum, maximum)
    number = numeric_value(value, name)
    raise InvalidInput, "#{name} must be between #{minimum.to_i} and #{maximum.to_i}" unless number.between?(minimum, maximum)

    number
  end

  def positive_number(value, name)
    number = numeric_value(value, name)
    raise InvalidInput, "#{name} must be greater than 0" unless number.positive?

    number
  end

  def numeric_value(value, name)
    number = Float(value)
    raise ArgumentError unless number.finite?

    number
  rescue ArgumentError, TypeError
    raise InvalidInput, "#{name} must be a valid number"
  end

  def positive_integer(value)
    number = Integer(value)
    raise InvalidInput, "limit must be a positive whole number" unless number.positive?

    number
  rescue ArgumentError, TypeError
    raise InvalidInput, "limit must be a positive whole number"
  end
end
