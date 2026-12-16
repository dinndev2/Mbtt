class EnablePostgisProximityIndexes < ActiveRecord::Migration[8.0]
  LOCATION_EXPRESSION = "ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography".freeze

  def up
    enable_extension "postgis"
    add_index :places, LOCATION_EXPRESSION, using: :gist, name: "index_places_on_geography"
    add_index :stops, LOCATION_EXPRESSION, using: :gist, name: "index_stops_on_geography"
  end

  def down
    remove_index :places, name: "index_places_on_geography"
    remove_index :stops, name: "index_stops_on_geography"
    disable_extension "postgis"
  end
end
