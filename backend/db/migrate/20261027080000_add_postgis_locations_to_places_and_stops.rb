class AddPostgisLocationsToPlacesAndStops < ActiveRecord::Migration[8.0]
  def up
    enable_extension "postgis"

    add_column :places, :location, :st_point, geographic: true, srid: 4326
    add_column :stops, :location, :st_point, geographic: true, srid: 4326
    add_index :places, :location, using: :gist
    add_index :stops, :location, using: :gist

    execute <<~SQL
      UPDATE places
      SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
      WHERE longitude IS NOT NULL AND latitude IS NOT NULL
    SQL
    execute <<~SQL
      UPDATE stops
      SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
      WHERE longitude IS NOT NULL AND latitude IS NOT NULL
    SQL
  end

  def down
    remove_index :stops, :location
    remove_index :places, :location
    remove_column :stops, :location
    remove_column :places, :location
  end
end
