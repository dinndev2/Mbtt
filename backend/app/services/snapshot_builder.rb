require "digest"

class SnapshotBuilder
  CACHE_DEPENDENCIES = [
    Category, Place, Island, Stop, Advisory, Image, PlaceCategory, PlaceVihicle,
    PlaceAccessLeg, PlaceFee, FareLeg, LastTrip, Vihicle, Route,
    ActiveStorage::Attachment, ActiveStorage::Blob
  ].freeze

  def call(request: nil)
    cache_key = [
      "api/v1/snapshot",
      Digest::SHA256.hexdigest(ActiveSupport::JSON.encode([
        CACHE_DEPENDENCIES.map { |model| model.all.cache_key },
        ActiveStorage::Current.url_options,
        request&.base_url
      ]))
    ]

    Rails.cache.fetch(cache_key) { build_snapshot }
  end

  private

  def build_snapshot
    dataset = {
      categories: Category.order(:name, :id).map { |category| CategorySerializer.one(category) },
      places: serialize_places,
      islands: Island.order(:name, :id).map { |island| IslandSerializer.one(island) },
      stops: Stop.includes(:images).order(:name, :id).map do |stop|
        serialized_stop = StopSerializer.one(stop, with_images: true)
        serialized_stop[:images] = serialized_stop[:images]
          .reject { |image| image[:license] == "unverified" }
          .sort_by { |image| image[:id] }
        serialized_stop
      end,
      advisories: Advisory.by_urgency.order(:external_id, :id).map { |advisory| AdvisorySerializer.one(advisory) },
      vihicles: Vihicle.all.sort_by { |vihicle| [ vihicle.name.downcase, vihicle.id ] }
        .map { |vihicle| VihicleSerializer.one(vihicle) },
      meta: {
        pax: 1,
        from_island: nil,
        island: nil,
        currency: "PHP",
        data_quality: "researched"
      }
    }

    version = Digest::SHA256.hexdigest(ActiveSupport::JSON.encode(canonical(dataset)))
    dataset.merge(version: version, generated_at: Time.current.utc.iso8601(6))
  end

  def serialize_places
    places = Place.includes(
      :categories, :vihicles, :stop, :images, :place_fees,
      place_access_legs: { fare_leg: [ :vihicle, :from_stop, :to_stop, :routes, :last_trips ] }
    ).where("prominence_tier IS NULL OR prominence_tier != ?", Place::UNVERIFIED_TIER).order(:name, :id)

    PlaceSerializer.many(places, pax: 1, connections: IslandConnection.new).map do |place|
      place[:categories] = place[:categories].sort_by { |category| [ category[:name].to_s.downcase, category[:slug].to_s, category[:id] ] }
      place[:vihicles] = place[:vihicles].sort_by { |vihicle| [ vihicle[:name].to_s.downcase, vihicle[:id] ] }
      place[:images] = place[:images].reject { |image| image[:license] == "unverified" }
                                         .sort_by { |image| image[:id] }
      place[:fare_estimates] = place[:fare_estimates].sort_by do |estimate|
        [ estimate[:option].to_s, ActiveSupport::JSON.encode(canonical(estimate)) ]
      end
      place[:fare_estimates].each do |estimate|
        estimate[:fees] = estimate[:fees].sort_by { |fee| ActiveSupport::JSON.encode(canonical(fee)) }
      end
      place
    end
  end

  def canonical(value)
    case value
    when Hash
      value.keys.sort_by(&:to_s).each_with_object({}) do |key, result|
        result[key.to_s] = canonical(value.fetch(key))
      end
    when Array
      value.map { |item| canonical(item) }
    else
      value
    end
  end
end
