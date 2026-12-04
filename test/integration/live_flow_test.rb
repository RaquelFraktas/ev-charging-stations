require "test_helper"

# Live mode end to end with OpenRouteService and AFDC replaced by fakes.
class LiveFlowTest < ActionDispatch::IntegrationTest
  setup do
    @env = ENV.to_h.slice("ORS_API_KEY", "AFDC_API_KEY")
    ENV["ORS_API_KEY"] = "test-ors-key"
    ENV.delete("AFDC_API_KEY")
  end

  teardown do
    ENV.delete("ORS_API_KEY")
    @env.each { |k, v| ENV[k] = v }
  end

  def line
    @line ||= Geo::RouteLine.new(Demo::Fixtures::ROUTE_POINTS, road_distance_m: Demo::Fixtures::ROUTE_DISTANCE_M,
                                                               duration_s: Demo::Fixtures::ROUTE_DURATION_S)
  end

  def afdc_station(id, miles, kw:, ports:, connector: "J1772COMBO")
    lat, lng = line.point_at(miles * Geo::METERS_PER_MILE)
    { "id" => id, "station_name" => "Stop #{id}", "latitude" => lat, "longitude" => lng, "distance" => 0.2,
      "ev_network" => "Test Network", "street_address" => "#{id} Main St", "city" => "Town", "state" => "NC",
      "access_code" => "public", "status_code" => "E", "restricted_access" => false,
      "ev_charging_units" => [ { "charging_level" => "dc_fast", "connectors" => { connector => { "power_kw" => kw, "port_count" => ports } } } ] }
  end

  def fakes
    stations = (1..16).map { |i| i * 30 }.map { |mi| afdc_station(mi, mi, kw: 150, ports: 4) }
    stations << afdc_station(999, 200, kw: 250, ports: 8, connector: "TESLA")
    get = lambda do |url, **|
      raise "unexpected GET #{url}" unless url.include?("/pelias/v1/search")

      lat, lng = url.include?("Orlando") ? Demo::Fixtures::ROUTE_POINTS.last : Demo::Fixtures::ROUTE_POINTS.first
      { "features" => [ { "geometry" => { "coordinates" => [ lng, lat ] }, "properties" => { "label" => "Place" } } ] }
    end
    post = lambda do |url, body:, headers: {}, **|
      case url
      when /directions/
        { "routes" => [ { "summary" => { "distance" => Demo::Fixtures::ROUTE_DISTANCE_M, "duration" => Demo::Fixtures::ROUTE_DURATION_S },
                          "geometry" => Geo::Polyline.encode(Demo::Fixtures::ROUTE_POINTS) } ] }
      when /matrix/
        from = body[:locations].first
        row = body[:locations].drop(1).map { |lng, lat| Geo.haversine_m(from[1], from[0], lat, lng) * 1.2 }
        { "distances" => [ row ], "durations" => [ row.map { |m| m / 29.0 } ] }
      when /nearby-route/
        raise "AFDC key must be in the X-Api-Key header, not the body" if body.key?(:api_key) || headers["X-Api-Key"].blank?

        { "fuel_stations" => body[:ev_charging_level] == "dc_fast" ? stations : [] }
      else raise "unexpected POST #{url}"
      end
    end
    { get: get, post: post }
  end

  test "creates a live trip from typed places and plans with a measured backup leg" do
    get "/api/config"
    assert response.parsed_body["live_available"]

    with_fake_http(**fakes) do
      post "/api/trips", params: { mode: "live", origin: { label: "New York, NY" }, destination: { label: "Orlando, FL" } }, as: :json
      assert_response :created
      trip = response.parsed_body
      assert_match(/OpenRouteService/, trip.dig("route", "source"))
      assert(trip["warnings"].any? { |w| w.include?("NACS-only") })
      assert(trip["warnings"].any? { |w| w.include?("No live port availability") })

      post "/api/trips/#{trip["id"]}/plan", params: { battery_pct: 80 }, as: :json
      assert_response :success
      plan = response.parsed_body["plan"]
      assert plan["primary"] && plan["backup"], plan["notes"].inspect
      assert_equal "measured", plan.dig("backup", "via_primary", "method")
      assert_equal "unknown", plan.dig("primary", "availability", "status")
      refute(plan["dc_stations"].any? { |s| s["name"] == "Stop 999" }, "NACS-only site excluded")
    end
  end

  test "a destination that can't be found is reported plainly" do
    f = fakes
    no_match = ->(url, **) { url.include?("Atlantis") ? { "features" => [] } : f[:get].call(url) }
    with_fake_http(get: no_match, post: f[:post]) do
      post "/api/trips", params: { mode: "live", destination: { label: "Atlantis" } }, as: :json
    end
    assert_response :unprocessable_entity
    assert_match(/Couldn't find/, response.parsed_body["error"])
  end
end
