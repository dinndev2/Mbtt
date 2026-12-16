class ProximitySearch
  MAX_RADIUS_KM = 100
  GLOBAL_RADIUS_METERS = 20_100_000
  MAX_TERMINALS = 100

  def initialize(latitude:, longitude:)
    @latitude = Float(latitude)
    @longitude = Float(longitude)
  end

  def nearby_places(radius_meters:, type: nil, vehicle_type: nil)
    scope = spatial_scope(Place, "places", radius_meters)
    scope = scope.joins(:categories).where(categories: { slug: type }) if type.present?
    scope = scope.joins(:vihicles).where(vihicles: { slug: vehicle_type }) if vehicle_type.present?
    scope.distinct.order("distance_meters ASC")
  end

  def nearby_terminals(radius_meters:, vehicle_type: nil)
    scope = spatial_scope(
      Stop.terminals.includes(departing_fare_legs: :routes, arriving_fare_legs: :routes),
      "stops",
      radius_meters
    )
    if vehicle_type.present?
      scope = scope
        .joins("INNER JOIN fare_legs ON fare_legs.from_stop_id = stops.id OR fare_legs.to_stop_id = stops.id")
        .joins("INNER JOIN vihicles ON vihicles.id = fare_legs.vihicle_id")
        .where(vihicles: { slug: vehicle_type })
        .distinct
    end
    scope.order("distance_meters ASC")
  end

  def nearby_sql(radius_meters:)
    spatial_scope(Place.all, "places", radius_meters).order("distance_meters ASC").to_sql
  end

  def nearest_terminals(vehicle_type: nil, limit: 20)
    nearby_terminals(radius_meters: GLOBAL_RADIUS_METERS, vehicle_type: vehicle_type).limit(limit)
  end

  private

  def spatial_scope(scope, table, radius_meters)
    radius = Float(radius_meters)
    point = "ST_SetSRID(ST_MakePoint(#{sql_number(@longitude)}, #{sql_number(@latitude)}), 4326)::geography"
    scope.where.not(location: nil)
      .where("ST_DWithin(#{table}.location, #{point}, #{sql_number(radius)})")
      .select("#{table}.*, ST_Distance(#{table}.location, #{point}) AS distance_meters")
  end

  def sql_number(number)
    format("%.8f", Float(number))
  end
end
