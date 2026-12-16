class EnablePostgisSpatialIndexes < ActiveRecord::Migration[8.0]
  def up
    unless connection.adapter_name == "PostgreSQL"
      raise ActiveRecord::MigrationError, "PostGIS spatial indexes require PostgreSQL; current adapter is #{connection.adapter_name}"
    end

    enable_extension "postgis"
    execute <<~SQL
      CREATE INDEX index_places_on_coordinates_gist
      ON places USING GIST (
        (ST_SetSRID(ST_MakePoint(longitude::double precision, latitude::double precision), 4326)::geography)
      )
    SQL
    execute <<~SQL
      CREATE INDEX index_stops_on_coordinates_gist
      ON stops USING GIST (
        (ST_SetSRID(ST_MakePoint(longitude::double precision, latitude::double precision), 4326)::geography)
      )
    SQL
  end

  def down
    remove_index :places, name: "index_places_on_coordinates_gist"
    remove_index :stops, name: "index_stops_on_coordinates_gist"
    disable_extension "postgis"
  end
end
