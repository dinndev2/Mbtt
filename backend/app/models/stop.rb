class Stop < ApplicationRecord
  # A terminal (location_type: :station) can contain several boarding bays.
  belongs_to :parent_stop, class_name: "Stop", optional: true
  has_one :fare
  has_many :child_stops, class_name: "Stop", foreign_key: :parent_stop_id

  has_many :stop_times
  has_many :trips, through: :stop_times
  has_many :departing_fare_legs, class_name: "FareLeg", foreign_key: :from_stop_id
  has_many :arriving_fare_legs, class_name: "FareLeg", foreign_key: :to_stop_id
  has_many :places
  has_many :images, as: :imageable, dependent: :destroy

  before_validation :sync_location_from_coordinates

  enum :location_type, { boarding: 0, station: 1 }
  enum :wheelchair_boarding, { unknown: 0, accessible: 1, not_accessible: 2 },
       prefix: :wheelchair

  validates :gtfs_id, presence: true, uniqueness: true
  validates :name, presence: true
  validates :latitude, inclusion: { in: -90..90 }, allow_nil: true
  validates :longitude, inclusion: { in: -180..180 }, allow_nil: true

  scope :terminals, -> { where(location_type: :station) }
  # Which island the stop sits on. Derived from the GTFS zone, which was
  # already drawn along municipality lines -- no municipality straddles two
  # islands, so the mapping is a lookup and not a judgement call. "Luzon"
  # covers the four mainland Bicol ports travellers arrive through.
  scope :on_island, ->(island) { where("LOWER(island) = ?", island.to_s.downcase) }

  # Aggregated solely from published or reported FareLeg schedules. Estimated
  # hours are intentionally not presented as known operating hours.
  def operating_hours
    intervals = known_operating_intervals
    return nil if intervals.empty?

    intervals.sort.uniq.map do |opens_at, closes_at|
      { opens_at: opens_at, closes_at: closes_at }
    end
  end

  # Returns nil when no associated leg establishes operating hours.
  def open_at?(time = Time.current)
    intervals = known_operating_intervals
    return nil if intervals.empty?

    minute = time.in_time_zone("Asia/Manila").hour * 60 + time.in_time_zone("Asia/Manila").min
    intervals.any? do |opens_at, closes_at|
      opening = clock_minutes(opens_at)
      closing = clock_minutes(closes_at)
      closing >= opening ? minute.between?(opening, closing) : minute >= opening || minute <= closing
    end
  end

  private

  def known_operating_intervals
    @known_operating_intervals ||= (departing_fare_legs.to_a + arriving_fare_legs.to_a).uniq.filter_map do |leg|
      next unless leg.schedule_confidence.in?(FareLeg::DERIVABLE_SCHEDULE_CONFIDENCES)

      if leg.schedule_kind == "departures"
        times = leg.departures(leg.direction_from(self)).sort
        [ clock_string(times.first), clock_string(times.last) ] if times.any?
      elsif leg.schedule_kind.in?(%w[window on_demand]) && leg.service_start.present? && leg.service_end.present?
        [ clock_string(leg.service_start), clock_string(leg.service_end) ]
      end
    end
  end

  def sync_location_from_coordinates
    self.location = if latitude.present? && longitude.present?
      RGeo::Geographic.spherical_factory(srid: 4326).point(longitude, latitude)
    end
  end

  def clock_string(value)
    value.respond_to?(:strftime) ? value.strftime("%H:%M") : value.to_s.first(5)
  end

  def clock_minutes(value)
    hours, minutes = value.split(":").first(2).map(&:to_i)
    hours * 60 + minutes
  end
end
