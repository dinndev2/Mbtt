class ProximitySearch
  PLACE_INDEX_NAME = "index_places_on_coordinates_gist".freeze
  STOP_INDEX_NAME = "index_stops_on_coordinates_gist".freeze
  PLACE_GEOGRAPHY_EXPRESSION = "ST_SetSRID(ST_MakePoint(longitude::double precision, latitude::double precision), 4326)::geography".freeze
  STOP_GEOGRAPHY_EXPRESSION = PLACE_GEOGRAPHY_EXPRESSION

  Result = Struct.new(:record, :distance_meters, :schedule_legs, keyword_init: true)

  def initialize(latitude:, longitude:)
    @latitude = latitude.to_f
    @longitude = longitude.to_f
  end

  def nearby_places(radius_km:, limit:, category: nil, vehicle_type: nil)
    geography = PLACE_GEOGRAPHY_EXPRESSION
    point = query_point
    places = Place.where.not(latitude: nil).where.not(longitude: nil)
    if category.present?
      place_ids = PlaceCategory.joins(:category).where(categories: { slug: category }).select(:place_id)
      places = places.where(id: place_ids)
    end
    if vehicle_type.present?
      place_ids = PlaceVihicle.joins(:vihicle).where(vihicles: { slug: vehicle_type }).select(:place_id)
      places = places.where(id: place_ids)
    end

    places
      .where("ST_DWithin(#{geography}, #{point}, ?)", radius_km * 1000)
      .select(Arel.sql("places.*, ST_Distance(#{geography}, #{point}) AS distance_meters"))
      .order(Arel.sql("distance_meters ASC, places.id ASC"))
      .limit(limit)
      .map { |place| Result.new(record: place, distance_meters: place[:distance_meters].to_f) }
  end

  def nearest_terminals(radius_km:, limit:, vehicle_type: nil)
    geography = STOP_GEOGRAPHY_EXPRESSION
    point = query_point
    terminals = Stop.terminals.where.not(latitude: nil).where.not(longitude: nil)
    if vehicle_type.present?
      matching_legs = FareLeg.joins(:vihicle).where(vihicles: { slug: vehicle_type })
      from_stop_ids = matching_legs.where.not(from_stop_id: nil).select(:from_stop_id)
      to_stop_ids = matching_legs.where.not(to_stop_id: nil).select(:to_stop_id)
      terminals = terminals.where(id: from_stop_ids).or(terminals.where(id: to_stop_ids))
    end

    records = terminals
      .where("ST_DWithin(#{geography}, #{point}, ?)", radius_km * 1000)
      .select(Arel.sql("stops.*, ST_Distance(#{geography}, #{point}) AS distance_meters"))
      .order(Arel.sql("distance_meters ASC, stops.id ASC"))
      .limit(limit)
      .to_a

    legs_by_stop = schedule_legs_for(records)
    records.map do |stop|
      Result.new(record: stop, distance_meters: stop[:distance_meters].to_f,
                 schedule_legs: legs_by_stop.fetch(stop.id, []))
    end
  end

  private

  def query_point
    connection = ActiveRecord::Base.connection
    longitude = connection.quote(@longitude)
    latitude = connection.quote(@latitude)
    "ST_SetSRID(ST_MakePoint(#{longitude}, #{latitude}), 4326)::geography"
  end

  def schedule_legs_for(stops)
    stop_ids = stops.map(&:id)
    return {} if stop_ids.empty?

    legs = FareLeg.includes(:routes).where("from_stop_id IN (:ids) OR to_stop_id IN (:ids)", ids: stop_ids)
    legs.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |leg, grouped|
      grouped[leg.from_stop_id] << leg if stop_ids.include?(leg.from_stop_id)
      grouped[leg.to_stop_id] << leg if stop_ids.include?(leg.to_stop_id)
    end
  end
end
