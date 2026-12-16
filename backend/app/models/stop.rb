class Stop < ApplicationRecord
  # A terminal (location_type: :station) can contain several boarding bays.
  belongs_to :parent_stop, class_name: "Stop", optional: true
  has_one :fare
  has_many :child_stops, class_name: "Stop", foreign_key: :parent_stop_id

  has_many :stop_times
  has_many :trips, through: :stop_times
  has_many :places
  has_many :images, as: :imageable, dependent: :destroy

  enum :location_type, { boarding: 0, station: 1 }
  enum :wheelchair_boarding, { unknown: 0, accessible: 1, not_accessible: 2 },
       prefix: :wheelchair

  validates :gtfs_id, presence: true, uniqueness: true
  validates :name, presence: true
  validates :latitude, inclusion: { in: -90..90 }, allow_nil: true
  validates :longitude, inclusion: { in: -180..180 }, allow_nil: true

  before_validation :sync_location_from_coordinates

  scope :terminals, -> { where(location_type: :station) }
  # Only FareLegs with an explicitly recorded start, end, and service-day
  # schedule make an operating window; missing research stays unknown.
  def operating_hours
    return @operating_hours if defined?(@operating_hours)
    return [] unless persisted?

    FareLeg.where("from_stop_id = :id OR to_stop_id = :id", id: id)
      .where.not(service_start: [nil, ""])
      .where.not(service_end: [nil, ""])
      .where.not(service_days: [nil, ""])
      .order(:service_start, :service_end)
      .map do |leg|
        { service_start: leg.service_start, service_end: leg.service_end, service_days: leg.service_days }
      end
  end

  def self.preload_operating_hours!(stops)
    return if stops.empty?

    ids = stops.map(&:id)
    legs = FareLeg.where("from_stop_id IN (:ids) OR to_stop_id IN (:ids)", ids: ids)
      .where.not(service_start: [nil, ""])
      .where.not(service_end: [nil, ""])
      .where.not(service_days: [nil, ""])
      .order(:service_start, :service_end)
    schedules = Hash.new { |hash, id| hash[id] = [] }
    legs.each do |leg|
      window = { service_start: leg.service_start, service_end: leg.service_end, service_days: leg.service_days }
      schedules[leg.from_stop_id] << window if ids.include?(leg.from_stop_id)
      schedules[leg.to_stop_id] << window if ids.include?(leg.to_stop_id)
    end
    stops.each { |stop| stop.instance_variable_set(:@operating_hours, schedules[stop.id]) }
  end

  # Nil means the timetable does not establish whether the stop is open.
  def open_at?(time = Time.current)
    windows = operating_hours
    return nil if windows.empty?

    day = time.strftime("%a").downcase
    previous_day = (time.to_date - 1).strftime("%a").downcase
    clock = time.strftime("%H:%M")
    windows.any? do |window|
      days = expanded_service_days(window[:service_days])
      start_time = window[:service_start].to_s[0, 5]
      end_time = window[:service_end].to_s[0, 5]
      if start_time <= end_time
        days.include?(day) && clock >= start_time && clock <= end_time
      else
        (days.include?(day) && clock >= start_time) ||
          (days.include?(previous_day) && clock <= end_time)
      end
    end
  end

  # Which island the stop sits on. Derived from the GTFS zone, which was
  # already drawn along municipality lines -- no municipality straddles two
  # islands, so the mapping is a lookup and not a judgement call. "Luzon"
  # covers the four mainland Bicol ports travellers arrive through.
  scope :on_island, ->(island) { where("LOWER(island) = ?", island.to_s.downcase) }

  private

  def sync_location_from_coordinates
    self.location = if latitude.present? && longitude.present?
      ProximitySearch.point_from_coordinates(longitude, latitude)
    end
  end

  def expanded_service_days(value)
    names = %w[mon tue wed thu fri sat sun]
    text = value.to_s.downcase.gsub(" ", "")
    return names if %w[daily everyday every-day].include?(text)
    return names.first(5) if %w[weekdays weekday].include?(text)
    return names.last(2) if %w[weekends weekend].include?(text)

    text.split(/[;,\/]/).flat_map do |part|
      first, last = part.split("-", 2)
      first_index = names.index(first.to_s[0, 3])
      last_index = names.index((last || first).to_s[0, 3])
      next [] unless first_index && last_index

      first_index <= last_index ? names[first_index..last_index] : names[first_index..] + names[..last_index]
    end.uniq
  end
end
