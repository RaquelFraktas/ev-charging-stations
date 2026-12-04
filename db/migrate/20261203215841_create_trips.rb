class CreateTrips < ActiveRecord::Migration[8.1]
  def change
    create_table :trips, id: :uuid do |t|
      t.string :mode, null: false, default: "demo"
      t.string :origin_label, null: false
      t.string :destination_label, null: false
      t.jsonb :origin, null: false, default: {}
      t.jsonb :destination, null: false, default: {}
      # { encoded_polyline:, distance_m:, duration_s:, source:, fetched_at: }
      t.jsonb :route, null: false, default: {}
      # Normalized station hashes; see Stations::Normalized for the shape.
      t.jsonb :stations, null: false, default: []
      t.jsonb :warnings, null: false, default: []
      t.timestamps
    end
  end
end
