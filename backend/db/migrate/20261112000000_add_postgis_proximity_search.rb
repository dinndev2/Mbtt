class AddPostgisProximitySearch < ActiveRecord::Migration[8.0]
  def up
    enable_extension "postgis"

    add_column :places, :location, :st_point, geographic: true, srid: 4326
    add_column :stops, :location, :st_point, geographic: true, srid: 4326
    add_column :stops, :opens_at, :time
    add_column :stops, :closes_at, :time

    execute <<~SQL
      UPDATE places
      SET location = ST_SetSRID(ST_MakePoint(longitude::double precision, latitude::double precision), 4326)::geography
      WHERE longitude IS NOT NULL AND latitude IS NOT NULL
    SQL
    execute <<~SQL
      UPDATE stops
      SET location = ST_SetSRID(ST_MakePoint(longitude::double precision, latitude::double precision), 4326)::geography
      WHERE longitude IS NOT NULL AND latitude IS NOT NULL
    SQL

    add_index :places, :location, using: :gist
    add_index :stops, :location, using: :gist
  end

  def down
    remove_index :places, :location
    remove_index :stops, :location
    remove_column :places, :location
    remove_column :stops, :location
    remove_column :stops, :opens_at
    remove_column :stops, :closes_at
    disable_extension "postgis"
  end
end
