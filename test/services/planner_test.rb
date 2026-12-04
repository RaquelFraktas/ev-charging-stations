require "test_helper"

class PlannerTest < ActiveSupport::TestCase
  MILE = Geo::METERS_PER_MILE

  setup do
    # Straight 300-mile route, 5 hours.
    @line = Geo::RouteLine.new([ [ 35.0, -80.0 ], [ 35.0, -74.7 ] ], road_distance_m: 300 * MILE, duration_s: 5 * 3600)
  end

  def station(id, mile, ports: 4, kw: 150, available: 2, spur_mi: 0.0, **extra)
    lat, lng = @line.point_at(mile * MILE)
    {
      id: id, name: id.to_s.upcase, network: "Net", lat: lat + (extra.delete(:lat_shift) || 0), lng: lng,
      category: "dc",
      connectors: [ { type: "CCS1", max_kw: kw, count: ports, available_count: available, out_of_service_count: 0,
                      availability_updated_at: "2026-12-03T12:00:00Z", source: "test" } ],
      station_status: { code: "operational", label: "Operational" },
      access: { public: true, restricted: false },
      route: { offset_m: mile * MILE, spur_m: spur_mi * MILE, spur_s: spur_mi * 120, method: "test" }
    }.merge(extra)
  end

  def plan(stations, battery:, range: 200, reserve: 20, backup_floor: 20, here_mi: 0)
    inputs = Planner.build_inputs(battery_pct: battery, range_miles: range, reserve_pct: reserve, backup_floor_pct: backup_floor)
    Planner.new(route_line: @line, stations: stations, position: { offset_m: here_mi * MILE, off_route_m: 0 }, inputs: inputs).call
  end

  test "primary reachable but its backup is not once we drive to the primary first: picks an earlier primary" do
    # 50% of a 200 mi working range, 20% reserve => 60 mi of planned driving.
    a = station(:a, 30, ports: 2, kw: 62)          # early, mediocre
    b = station(:b, 55, ports: 8, kw: 350)         # best stop, reachable (arrive 22.5%)
    c = station(:c, 100)                           # beyond reach from B with zero charge gained
    result = plan([ a, b, c ], battery: 50)

    b_view = result[:dc_stations].find { |s| s[:id] == :b }
    assert b_view[:leg][:reachable], "B itself is reachable"
    assert_in_delta 22.5, b_view[:leg][:arrival_pct], 0.1

    assert_equal :a, result[:primary][:id], "falls back to the earlier primary"
    assert_equal :b, result[:backup][:id]
    assert_equal "ok", result[:backup_status]
    # Backup check assumes zero charge at A: 30 mi to A + 25 mi to B = 55 mi => 50 - 27.5 = 22.5%
    assert_in_delta 22.5, result[:backup][:via_primary][:arrival_pct], 0.1
    assert(result[:notes].any? { |n| n.include?("Skipped B") }, "explains why B was skipped: #{result[:notes].inspect}")
  end

  test "says clearly when no backup is reachable" do
    a = station(:a, 50)
    b = station(:b, 150)
    result = plan([ a, b ], battery: 50)
    assert_equal :a, result[:primary][:id]
    assert_nil result[:backup]
    assert_equal "none", result[:backup_status]
    assert_match(/No reachable backup/, result[:notes].first)
  end

  test "prefers a backup at a different site over one in the same lot" do
    a = station(:a, 40)
    same_lot = station(:a2, 40, lat_shift: 0.0005) # ~55 m away
    other = station(:b, 50, ports: 2, kw: 62)
    result = plan([ a, same_lot, other ], battery: 80, range: 200)
    refute_equal result[:primary][:id], result[:backup][:id]
    refute result[:backup][:same_site], "picked a different site: #{result[:backup][:id]}"
  end

  test "flags same-site-only backups" do
    a = station(:a, 40)
    same_lot = station(:a2, 40, lat_shift: 0.0005)
    result = plan([ a, same_lot ], battery: 50)
    assert_equal "same_site_only", result[:backup_status]
  end

  test "no reachable charger at all" do
    result = plan([ station(:far, 150) ], battery: 40)
    assert_nil result[:primary]
    assert_match(/No compatible DC fast charger is reachable/, result[:headline])
  end

  test "out-of-service, restricted, and temporarily unavailable stations are listed but never recommended" do
    broken = station(:broken, 20, available: 0).tap { |s| s[:connectors][0][:out_of_service_count] = 4 }
    private_lot = station(:private, 22, access: { public: true, restricted: true, detail: "Hotel guests only" })
    closed = station(:closed, 24, station_status: { code: "temporarily_unavailable", label: "Temporarily unavailable" })
    ok1 = station(:ok1, 30)
    ok2 = station(:ok2, 45)
    result = plan([ broken, private_lot, closed, ok1, ok2 ], battery: 50)
    ids = [ result[:primary][:id], result[:backup][:id] ]
    assert_empty ids & %i[broken private closed]
    assert_equal 5, result[:dc_stations].size
    assert_equal "out_of_service", result[:dc_stations].find { |s| s[:id] == :broken }[:availability][:status]
  end

  test "caps effective charging speed at the car's 100 kW" do
    result = plan([ station(:fast, 30, kw: 350), station(:b, 45) ], battery: 50)
    assert_equal 100, result[:dc_stations].first[:compatible][:effective_kw]
    assert_match(/350 kW rated \(car takes 100\)/, result[:dc_stations].first[:reason] || result[:primary][:reason])
  end

  test "measured primary->backup distance overrides the along-route estimate" do
    a = station(:a, 30)
    b = station(:b, 55)
    inputs = Planner.build_inputs(battery_pct: 50, range_miles: 200)
    measured = { [ :a, :b ] => { meters: 40 * MILE, seconds: 2400 } } # winding road: 40 mi, not 25
    result = Planner.new(route_line: @line, stations: [ a, b ], position: { offset_m: 0, off_route_m: 0 },
                         inputs: inputs, pair_distances: measured).call
    # 30 + 40 = 70 mi => 15% < 20% floor, so no backup after A either
    assert_equal "none", result[:backup_status]
  end

  test "preferences filter the primary but backups still come from all eligible stations" do
    a = station(:a, 30, amenities: { restroom: false })
    b = station(:b, 40, amenities: { restroom: true })
    prefs = { "restroom" => "required", "card_payment" => "ignore", "contactless_payment" => "ignore",
              "available_now" => "ignore", "min_kw" => nil, "max_extra_minutes" => nil,
              "prefer_networks" => [], "avoid_networks" => [], "unsupported_requests" => [ "coffee" ] }
    inputs = Planner.build_inputs(battery_pct: 50, range_miles: 200)
    result = Planner.new(route_line: @line, stations: [ a, b ], position: { offset_m: 0, off_route_m: 0 },
                         inputs: inputs, preferences: prefs).call
    assert_equal :b, result[:primary][:id]
    assert_equal :a, result[:backup][:id]
  end
end
