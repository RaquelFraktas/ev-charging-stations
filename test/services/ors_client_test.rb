require "test_helper"

class OrsClientTest < ActiveSupport::TestCase
  PTS = [ [ 40.7128, -74.006 ], [ 39.95, -75.16 ], [ 38.9, -77.03 ] ].freeze

  test "route geocodes addresses, sends lng,lat, keeps the key in a header" do
    sent = nil
    get = lambda do |url, headers:, **|
      assert_includes url, "/pelias/v1/search?"
      assert_includes url, "boundary.country=US"
      refute_includes url, "secret", "key must not be in the URL"
      assert_equal "secret", headers["Authorization"]
      lat, lng = url.include?("New+York") ? PTS.first : PTS.last
      { "features" => [ { "geometry" => { "coordinates" => [ lng, lat ] }, "properties" => { "label" => "x" } } ] }
    end
    post = lambda do |url, body:, headers:, **|
      assert url.end_with?("/openrouteservice/v2/directions/driving-car/json")
      assert_equal "secret", headers["Authorization"]
      sent = body
      { "routes" => [ { "summary" => { "distance" => 362_000.4, "duration" => 13_000.6 }, "geometry" => Geo::Polyline.encode(PTS) } ] }
    end

    route = with_fake_http(get: get, post: post) do
      Routing::OrsClient.new(api_key: "secret").route(origin: { address: "New York, NY" }, destination: { address: "Washington, DC" })
    end
    assert_equal [ [ -74.006, 40.7128 ], [ -77.03, 38.9 ] ], sent[:coordinates]
    assert_equal 362_000, route["distance_m"]
    assert_equal 13_001, route["duration_s"]
    assert_equal PTS, Geo::Polyline.decode(route["encoded_polyline"])
    assert_equal({ "lat" => 38.9, "lng" => -77.03 }, route["end"])
    assert_match(/OpenRouteService/, route["source"])
  end

  test "a place that can't be found is a 422, not an upstream failure" do
    err = with_fake_http(get: ->(_url, **) { { "features" => [] } }) do
      assert_raises(HttpJson::Error) { Routing::OrsClient.new(api_key: "k").route(origin: { address: "Nowhereville" }, destination: { lat: 1, lng: 2 }) }
    end
    assert_equal 422, err.status
  end

  test "matrix maps destination indices and skips unroutable pairs" do
    post = lambda do |_url, body:, **|
      assert_equal [ 0 ], body[:sources]
      assert_equal [ 1, 2 ], body[:destinations]
      { "distances" => [ [ 1000.0, nil ] ], "durations" => [ [ 60.0, nil ] ] }
    end
    out = with_fake_http(post: post) do
      Routing::OrsClient.new(api_key: "k").matrix(origin: { lat: 1, lng: 2 }, destinations: [ { lat: 1, lng: 3 }, { lat: 1, lng: 4 } ])
    end
    assert_equal({ 0 => { meters: 1000.0, seconds: 60.0 } }, out)
  end

  test "HttpJson reads both string and object error bodies" do
    assert_equal "Access to this API has been disallowed", HttpJson.error_message('{"error": "Access to this API has been disallowed"}')
    assert_equal "Route could not be found", HttpJson.error_message('{"error": {"code": 2009, "message": "Route could not be found"}}')
    assert_nil HttpJson.error_message("<html>410</html>")
  end

  test "autocomplete returns labeled suggestions, US only, key in a header" do
    get = lambda do |url, headers:, **|
      assert_includes url, "/pelias/v1/autocomplete?"
      assert_includes url, "text=orla"
      assert_includes url, "boundary.country=US"
      refute_includes url, "secret"
      assert_equal "secret", headers["Authorization"]
      { "features" => [
        { "geometry" => { "coordinates" => [ -81.38, 28.54 ] }, "properties" => { "label" => "Orlando, FL, USA" } },
        { "geometry" => { "coordinates" => [ -81.38, 28.54 ] }, "properties" => { "label" => "Orlando, FL, USA" } },
        { "geometry" => {}, "properties" => { "label" => "No coordinates" } }
      ] }
    end
    places = with_fake_http(get: get) { Routing::OrsClient.new(api_key: "secret").autocomplete("orla") }
    assert_equal [ { label: "Orlando, FL, USA", lat: 28.54, lng: -81.38 } ], places
  end
end
