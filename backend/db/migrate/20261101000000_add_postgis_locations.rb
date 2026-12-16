class AddPostgisLocations < ActiveRecord::Migration[8.0]
  def up
    enable_extension "postgis"
    add_column :places, :location, :st_point, geographic: true, srid: 4326
    add_column :stops, :location, :st_point, geographic: true, srid: 4326

    execute <<~SQL
      UPDATE places
      SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
      WHERE latitude IS NOT NULL AND longitude IS NOT NULL
    SQL

    execute <<~SQL
      UPDATE stops
      SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
      WHERE latitude IS NOT NULL AND longitude IS NOT NULL
    SQL

    add_index :places, :location, using: :gist
    add_index :stops, :location, using: :gist
  end

  def down
    remove_index :places, :location
    remove_index :stops, :location
    remove_column :places, :location
    remove_column :stops, :location
  end
end
