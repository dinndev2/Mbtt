class ProximityResultSerializer < ApplicationSerializer
  def as_json(*)
    result = self.record
    record = result.record
    json = {
      id: record.id,
      type: result.type,
      name: record.name,
      latitude: record.latitude&.to_f,
      longitude: record.longitude&.to_f,
      distance_meters: result.distance_meters
    }
    if result.type == "terminal"
      json[:operating_hours] = record.operating_hours
      json[:is_open] = record.open_at?(Time.current)
    end
    json
  end
end
