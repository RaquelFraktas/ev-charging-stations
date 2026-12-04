require "test_helper"

class StationsTest < ActiveSupport::TestCase
  test "availability distinguishes free, occupied, out of service, and unknown" do
    c = ->(count, avail, oos) { { type: "CCS1", count: count, available_count: avail, out_of_service_count: oos, availability_updated_at: "t" } }
    assert_equal "available", Stations::Availability.summarize([ c.(4, 1, 0) ])[:status]
    assert_equal "occupied", Stations::Availability.summarize([ c.(4, 0, 1) ])[:status]
    assert_equal "out_of_service", Stations::Availability.summarize([ c.(4, 0, 4) ])[:status]
    assert_equal "unknown", Stations::Availability.summarize([ c.(4, nil, nil) ])[:status]
    assert_equal "unknown", Stations::Availability.summarize([])[:status]
  end

  test "polyline round-trips" do
    pts = [ [ 40.7128, -74.006 ], [ 38.9, -77.03 ], [ 28.54, -81.38 ] ]
    assert_equal pts, Geo::Polyline.decode(Geo::Polyline.encode(pts))
  end

  test "AFDC per-unit connectors give exact CCS1 port counts" do
    raw = {
      "ev_charging_units" => [
        { "charging_level" => "dc_fast", "connectors" => { "J1772COMBO" => { "power_kw" => 180.0, "port_count" => 1 }, "CHADEMO" => { "power_kw" => nil, "port_count" => 0 } } },
        { "charging_level" => "dc_fast", "connectors" => { "CHADEMO" => { "power_kw" => 180.0, "port_count" => 1 } } }
      ]
    }
    list, exact = Stations::AfdcClient.connectors_for(raw)
    assert exact
    ccs = list.find { |c| c[:type] == "CCS1" }
    assert_equal 1, ccs[:count]
    assert_equal 180.0, ccs[:max_kw]
  end

  test "AFDC duplicate DC + Level 2 listings collapse to one station" do
    line = Geo::RouteLine.new([ [ 35.0, -80.0 ], [ 35.0, -79.0 ] ], road_distance_m: 100_000, duration_s: 3600)
    raw = { "id" => 7, "station_name" => "Mall", "latitude" => 35.001, "longitude" => -79.5, "distance" => 0.1,
            "access_code" => "public", "status_code" => "E", "ev_network_web" => "javascript:alert(1)",
            "ev_charging_units" => [ { "charging_level" => "dc_fast", "connectors" => { "J1772COMBO" => { "power_kw" => 150, "port_count" => 2 } } } ] }
    s = Stations::AfdcClient.normalize(raw, line)
    assert_equal "dc", s[:category]
    assert_nil s.dig(:links, :operator), "only http(s) operator links"
    assert_equal "unknown", Stations::Availability.summarize(s[:connectors])[:status]
  end
end
