class Stop < ApplicationRecord
  # A terminal (location_type: :station) can contain several boarding bays.
  belongs_to :parent_stop, class_name: "Stop", optional: true
  has_one :fare
  has_many :child_stops, class_name: "Stop", foreign_key: :parent_stop_id

  has_many :stop_times
  has_many :trips, through: :stop_times
  has_many :origin_fare_legs, class_name: "FareLeg", foreign_key: :from_stop_id, inverse_of: :from_stop
  has_many :destination_fare_legs, class_name: "FareLeg", foreign_key: :to_stop_id, inverse_of: :to_stop
  has_many :places
  has_many :images, as: :imageable, dependent: :destroy

  enum :location_type, { boarding: 0, station: 1 }
  enum :wheelchair_boarding, { unknown: 0, accessible: 1, not_accessible: 2 },
       prefix: :wheelchair

  validates :gtfs_id, presence: true, uniqueness: true
  validates :name, presence: true
  validates :latitude, inclusion: { in: -90..90 }, allow_nil: true
  validates :longitude, inclusion: { in: -180..180 }, allow_nil: true

  scope :terminals, -> { where(location_type: :station) }
  scope :terminal_roles, -> { where(role: %w[terminal gateway]) }

  # Report only hours supported by a trusted schedule. These describe known
  # transport service windows, not unresearched physical terminal opening hours.
  def operating_hours
    (origin_fare_legs.to_a + destination_fare_legs.to_a).uniq(&:id).filter_map do |leg|
      next unless FareLeg::DERIVABLE_SCHEDULE_CONFIDENCES.include?(leg.schedule_confidence)

      if leg.schedule_kind == "window"
        start_at = normalized_clock(leg.service_start)
        end_at = normalized_clock(leg.service_end)
        { start: start_at, end: end_at, confidence: leg.schedule_confidence } if start_at && end_at
      elsif leg.schedule_kind == "departures"
        direction = leg.from_stop_id == id ? :out : :back
        times = leg.departures(direction).filter_map { |value| normalized_clock(value) }.sort
        { start: times.first, end: times.last, confidence: leg.schedule_confidence } if times.any?
      end
    end.uniq
  end

  def open_at?(time = Time.current)
    hours = operating_hours
    return nil if hours.empty?

    local_time = time.in_time_zone
    clock = local_time.strftime("%H:%M")
    hours.any? { |window| window[:start] <= clock && clock <= window[:end] }
  end
  # Which island the stop sits on. Derived from the GTFS zone, which was
  # already drawn along municipality lines -- no municipality straddles two
  # islands, so the mapping is a lookup and not a judgement call. "Luzon"
  # covers the four mainland Bicol ports travellers arrive through.
  scope :on_island, ->(island) { where("LOWER(island) = ?", island.to_s.downcase) }

  private

  def normalized_clock(value)
    match = value.to_s.match(/\A(\d{1,2}):([0-5]\d)\z/)
    return nil unless match && match[1].to_i.between?(0, 23)

    format("%02d:%02d", match[1].to_i, match[2].to_i)
  end
end
