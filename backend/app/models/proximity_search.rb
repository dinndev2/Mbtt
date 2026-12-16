class ProximitySearch
  DEFAULT_RADIUS_METERS = 5_000
  MAX_RADIUS_METERS = 50_000
  DEFAULT_LIMIT = 20
  MAX_LIMIT = 100

  def initialize(latitude:, longitude:, radius_meters: DEFAULT_RADIUS_METERS,
                 category: nil, vehicle: nil, limit: DEFAULT_LIMIT)
    @latitude = latitude.to_f
    @longitude = longitude.to_f
    @radius_meters = radius_meters.to_f
    @category = category.presence
    @vehicle = vehicle.presence
    @limit = limit.to_i
  end

  def places_relation
    scope = spatial_scope(Place, "places")
    scope = scope.joins(:categories).where(categories: { slug: category }).distinct if category
    scope = scope.joins(:vihicles).where(vihicles: { slug: vehicle }).distinct if vehicle
    scope.includes(
      :categories, :vihicles, :stop, :images, :place_fees,
      place_access_legs: { fare_leg: [ :vihicle, :from_stop, :to_stop, :routes, :last_trips ] }
    )
  end

  def terminals_relation
    spatial_scope(Stop.terminals, "stops").includes(:images)
  end

  def places
    places_relation.limit(limit)
  end

  def terminals
    terminals_relation.limit(limit)
  end

  private

  attr_reader :latitude, :longitude, :radius_meters, :category, :vehicle, :limit

  def spatial_scope(relation, table)
    point = ApplicationRecord.sanitize_sql_array(
      [ "ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography", longitude, latitude ]
    )
    distance = "ST_Distance(#{table}.location, #{point})"
    relation
      .where("ST_DWithin(#{table}.location, #{point}, ?)", radius_meters)
      .select("#{table}.*, #{distance} AS distance_meters")
      .order(Arel.sql("distance_meters ASC"))
  end
end
