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

  before_validation :sync_location

  scope :terminals, -> { where(location_type: :station) }
  # Which island the stop sits on. Derived from the GTFS zone, which was
  # already drawn along municipality lines -- no municipality straddles two
  # islands, so the mapping is a lookup and not a judgement call. "Luzon"
  # covers the four mainland Bicol ports travellers arrive through.
  scope :on_island, ->(island) { where("LOWER(island) = ?", island.to_s.downcase) }

  def sync_location
    self.location = if latitude.present? && longitude.present?
      RGeo::Geographic.spherical_factory(srid: 4326).point(longitude.to_f, latitude.to_f)
    end
  end

  # Operating hours are daily local times. Nil means the schedule is unknown,
  # not that the terminal is closed.
  def open_now?(at: Time.current)
    return nil unless opens_at && closes_at

    current = at.in_time_zone("Asia/Manila").seconds_since_midnight
    opens = opens_at.seconds_since_midnight
    closes = closes_at.seconds_since_midnight
    opens <= closes ? current >= opens && current < closes : current >= opens || current < closes
  end
end
