class AddGeographyToPlacesAndStops < ActiveRecord::Migration[8.0]
  def up
    enable_extension "postgis"

    add_column :places, :location, :st_point, geographic: true, srid: 4326
    add_column :stops, :location, :st_point, geographic: true, srid: 4326

    execute <<~SQL
      UPDATE places
      SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
      WHERE longitude IS NOT NULL AND latitude IS NOT NULL;

      UPDATE stops
      SET location = ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography
      WHERE longitude IS NOT NULL AND latitude IS NOT NULL;
    SQL

    add_index :places, :location, using: :gist, name: "index_places_on_location"
    add_index :stops, :location, using: :gist, name: "index_stops_on_location"

    execute <<~SQL
      CREATE FUNCTION sync_geography_location() RETURNS trigger AS $$
      BEGIN
        IF NEW.longitude IS NULL OR NEW.latitude IS NULL THEN
          NEW.location := NULL;
        ELSE
          NEW.location := ST_SetSRID(ST_MakePoint(NEW.longitude, NEW.latitude), 4326)::geography;
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;

      CREATE TRIGGER places_sync_geography_location
      BEFORE INSERT OR UPDATE OF longitude, latitude ON places
      FOR EACH ROW EXECUTE FUNCTION sync_geography_location();

      CREATE TRIGGER stops_sync_geography_location
      BEFORE INSERT OR UPDATE OF longitude, latitude ON stops
      FOR EACH ROW EXECUTE FUNCTION sync_geography_location();
    SQL
  end

  def down
    execute <<~SQL
      DROP TRIGGER IF EXISTS places_sync_geography_location ON places;
      DROP TRIGGER IF EXISTS stops_sync_geography_location ON stops;
      DROP FUNCTION IF EXISTS sync_geography_location();
    SQL
    remove_index :places, name: "index_places_on_location"
    remove_index :stops, name: "index_stops_on_location"
    remove_column :places, :location
    remove_column :stops, :location
  end
end
