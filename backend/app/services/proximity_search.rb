class ProximitySearch
  MAX_RADIUS_KM = 50
  MAX_TERMINAL_LIMIT = 20

  def initialize(latitude:, longitude:, radius_km: 5, category: nil, vehicle: nil)
    @latitude = coordinate(latitude, "latitude", -90, 90)
    @longitude = coordinate(longitude, "longitude", -180, 180)
    radius = number(radius_km, "radius_km")
    raise ArgumentError, "radius_km must be greater than zero" unless radius.positive?

    @radius_km = [ radius, MAX_RADIUS_KM ].min
    @category = category.presence
    @vehicle = vehicle.presence
  end

  def nearby_places
    nearby_scope(Place.all, "places").then do |scope|
      scope = scope.joins(:categories).where(categories: { slug: category }).distinct if category
      scope = scope.joins(:vihicles).where(vihicles: { slug: vehicle }).distinct if vehicle
      scope.order(Arel.sql("distance_meters ASC"))
    end
  end

  def nearby_terminals
    nearby_scope(Stop.terminals, "stops").order(Arel.sql("distance_meters ASC"))
  end

  def nearest_terminals(limit: 5)
    count = integer(limit, "limit")
    unless count.between?(1, MAX_TERMINAL_LIMIT)
      raise ArgumentError, "limit must be between 1 and #{MAX_TERMINAL_LIMIT}"
    end

    distance_scope(Stop.terminals, "stops")
      .order(Arel.sql("distance_meters ASC"))
      .limit(count)
  end

  private

  attr_reader :latitude, :longitude, :radius_km, :category, :vehicle

  def nearby_scope(scope, table)
    expression = point_expression
    scope
      .where("ST_DWithin(#{table}.location, #{expression}, ?)", radius_km * 1000)
      .select("#{table}.*, ST_Distance(#{table}.location, #{expression}) AS distance_meters")
  end

  def distance_scope(scope, table)
    expression = point_expression
    scope.select("#{table}.*, ST_Distance(#{table}.location, #{expression}) AS distance_meters")
  end

  # The values have already been parsed as finite numbers and bounded. The
  # expression is numeric-only SQL, with longitude in PostGIS's x position.
  def point_expression
    "ST_SetSRID(ST_MakePoint(#{longitude}, #{latitude}), 4326)::geography"
  end

  def coordinate(value, name, minimum, maximum)
    parsed = number(value, name)
    raise ArgumentError, "#{name} must be between #{minimum} and #{maximum}" unless parsed.between?(minimum, maximum)

    parsed
  end

  def number(value, name)
    raise ArgumentError, "#{name} is required" if value.blank?

    parsed = Float(value)
    raise ArgumentError, "#{name} must be a finite number" unless parsed.finite?

    parsed
  rescue TypeError, ArgumentError => error
    raise error if error.message.start_with?(name)

    raise ArgumentError, "#{name} must be a number"
  end

  def integer(value, name)
    text = value.to_s
    raise ArgumentError, "#{name} must be an integer" unless text.match?(/\A\d+\z/)

    text.to_i
  end
end
