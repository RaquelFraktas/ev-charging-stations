require "test_helper"

class PlacesTest < ActionDispatch::IntegrationTest
  setup { @key = ENV["ORS_API_KEY"] }
  teardown { @key ? ENV["ORS_API_KEY"] = @key : ENV.delete("ORS_API_KEY") }

  test "returns suggestions from OpenRouteService autocomplete" do
    ENV["ORS_API_KEY"] = "test-ors-key"
    get = ->(url, **) { { "features" => [ { "geometry" => { "coordinates" => [ -81.38, 28.54 ] }, "properties" => { "label" => "Orlando, FL, USA" } } ] } }
    with_fake_http(get: get) { get "/api/places", params: { q: "Orla" } }
    assert_response :success
    assert_equal [ { "label" => "Orlando, FL, USA", "lat" => 28.54, "lng" => -81.38 } ], response.parsed_body["places"]
  end

  test "short queries and missing key return no suggestions without calling out" do
    ENV["ORS_API_KEY"] = "test-ors-key"
    with_fake_http { get "/api/places", params: { q: "Or" } }
    assert_equal [], response.parsed_body["places"]

    ENV.delete("ORS_API_KEY")
    with_fake_http { get "/api/places", params: { q: "Orlando" } }
    assert_equal [], response.parsed_body["places"]
  end
end
