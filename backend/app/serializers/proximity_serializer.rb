class ProximitySerializer
  def self.places(records)
    records.map do |record|
      PlaceSerializer.one(record).merge(distance_meters: record.distance_meters.to_f)
    end
  end

  def self.terminals(records)
    records.map do |record|
      StopSerializer.one(record).merge(
        distance_meters: record.distance_meters.to_f,
        operating_state: "unknown"
      )
    end
  end
end
