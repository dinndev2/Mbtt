class ProximitySearch
  LOCATION_EXPRESSION = "ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography".freeze

  def initialize(latitude:, longitude:, radius_km: 5, type: "all", category: nil, vehicle_type: nil, limit: 20)
    @latitude = latitude.to_f
    @longitude = longitude.to_f
    @radius_meters = radius_km.to_f * 1_000
    @type = type
    @category = category
    @vehicle_type = vehicle_type
    @limit = limit.to_i
  end

  def nearby
    records = []
    records.concat(places.to_a) unless type == "terminal"
    if type != "place" && category.blank? && vehicle_type.blank?
      records.concat(terminals.to_a)
    end
    records.sort_by { |record| [record.distance_meters.to_f, record.class.name, record.id] }.first(limit)
  end

  def nearest_terminals
    terminal_scope.order(Arel.sql("distance_meters ASC, stops.id ASC")).limit(limit)
  end

  # Public for the query-plan regression test and callers that need a single
  # result class. Both scopes retain the indexed DWithin filter.
  def places
    place_scope
  end

  def terminals
    terminal_scope.order(Arel.sql("distance_meters ASC, stops.id ASC")).limit(limit)
  end

  private

  attr_reader :latitude, :longitude, :radius_meters, :type, :category, :vehicle_type, :limit

  def place_scope
    scope = Place.where.not(latitude: nil, longitude: nil)
      .where(within_radius_sql, longitude, latitude, radius_meters)
      .select("places.*", distance_sql)

    scope = scope.joins(:categories).where(categories: { slug: category }).distinct if category.present?
    scope = scope.joins(:vihicles).where(vihicles: { slug: vehicle_type }).distinct if vehicle_type.present?
    scope.order(Arel.sql("distance_meters ASC, places.id ASC")).limit(limit)
  end

  def terminal_scope
    Stop.terminal_roles.where.not(latitude: nil, longitude: nil)
      .where(within_radius_sql, longitude, latitude, radius_meters)
      .select("stops.*", distance_sql)
  end

  def within_radius_sql
    "ST_DWithin(#{LOCATION_EXPRESSION}, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography, ?)"
  end

  def distance_sql
    ApplicationRecord.sanitize_sql_array([
      "ST_Distance(#{LOCATION_EXPRESSION}, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography) AS distance_meters",
      longitude, latitude
    ])
  end
end
