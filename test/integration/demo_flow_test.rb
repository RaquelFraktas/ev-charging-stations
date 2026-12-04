require "test_helper"

class DemoFlowTest < ActionDispatch::IntegrationTest
  test "demo: create trip, plan, refresh from a new position with updated battery" do
    get "/api/config"
    assert_response :success
    assert_equal 100, response.parsed_body.dig("vehicle", "max_dc_kw")

    post "/api/trips", params: { mode: "demo", origin: { label: "New York, NY" }, destination: { label: "Orlando, FL" } }, as: :json
    assert_response :created
    trip = response.parsed_body
    assert_match(/DEMO MODE/, trip["warnings"].first)

    post "/api/trips/#{trip["id"]}/plan", params: { battery_pct: 80 }, as: :json
    assert_response :success
    plan = response.parsed_body["plan"]
    assert plan["primary"], "has a primary"
    assert plan["backup"], "has a backup"
    refute_includes plan["dc_stations"].map { |s| s["name"] }, "Lumberton NACS-only Lot (demo)"
    assert plan["l2_stations"].any?
    offsets = plan["dc_stations"].map { |s| s.dig("route", "offset_m") }
    assert_equal offsets.sort, offsets, "stations in route order"

    # Passenger updates battery and refreshes from Florence, SC (~mile 620 on the fixture route).
    post "/api/trips/#{trip["id"]}/plan", params: { battery_pct: 45, lat: 34.19, lng: -79.76 }, as: :json
    assert_response :success
    refreshed = response.parsed_body["plan"]
    assert refreshed["position"]["offset_m"] > 900_000
    assert(refreshed["dc_stations"].all? { |s| s.dig("route", "offset_m") >= refreshed["position"]["offset_m"] - 1_000 })
  end

  test "live mode without a key is refused clearly" do
    ENV.delete("ORS_API_KEY")
    post "/api/trips", params: { mode: "live" }, as: :json
    assert_response :unprocessable_entity
    assert_match(/ORS_API_KEY/, response.parsed_body["error"])
  end
end
