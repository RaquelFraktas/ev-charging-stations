# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_03_215841) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "trips", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "mode", default: "demo", null: false
    t.string "origin_label", null: false
    t.string "destination_label", null: false
    t.jsonb "origin", default: {}, null: false
    t.jsonb "destination", default: {}, null: false
    t.jsonb "route", default: {}, null: false
    t.jsonb "stations", default: [], null: false
    t.jsonb "warnings", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end
end
