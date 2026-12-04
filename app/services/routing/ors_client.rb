module Routing
  # OpenRouteService (HeiGIT), free tier. Routes, route matrix and address lookup.
  #
  # Checked 2026-12-03. api.openrouteservice.org was shut down 2026-11-24 in favour of
  # api.heigit.org/<service>/<version> (ORS forum: "Deprecating api.openrouteservice.org
  # in favour of api.heigit.org"). Request/response shapes:
  # https://giscience.github.io/openrouteservice/api-reference/endpoints/directions/
  # https://giscience.github.io/openrouteservice/api-reference/endpoints/matrix/
  # https://giscience.github.io/openrouteservice/api-reference/endpoints/geocoder/ (Pelias)
  # Coordinates go out as [lng, lat]. Directions geometry is an encoded polyline,
  # precision 1e5 (no elevation requested). Driving routes are capped at 6,000 km.
  class OrsClient
    BASE = ENV.fetch("ORS_BASE_URL", "https://api.heigit.org").chomp("/").freeze
    DIRECTIONS_URL = "#{BASE}/openrouteservice/v2/directions/driving-car/json".freeze
    MATRIX_URL = "#{BASE}/openrouteservice/v2/matrix/driving-car".freeze
    GEOCODE_URL = "#{BASE}/pelias/v1/search".freeze
    AUTOCOMPLETE_URL = "#{BASE}/pelias/v1/autocomplete".freeze
    SOURCE = "OpenRouteService (OpenStreetMap data)".freeze
    SNAP_RADIUS_M = 5_000

    def self.configured?
      ENV["ORS_API_KEY"].present?
    end

    def initialize(api_key: ENV["ORS_API_KEY"])
      @api_key = api_key
    end

    # origin/destination: { lat:, lng: } or { address: "..." }
    def route(origin:, destination:)
      from = resolve(origin)
      to = resolve(destination)
      data = HttpJson.post(DIRECTIONS_URL, body: {
        coordinates: [ [ from[:lng], from[:lat] ], [ to[:lng], to[:lat] ] ],
        instructions: false,
        # A city's geocoded center is often not on a road; the default snap radius is 350 m.
        radiuses: [ SNAP_RADIUS_M, SNAP_RADIUS_M ],
        preference: "recommended",
        units: "m"
      }, headers: auth, label: "OpenRouteService directions")
      r = Array(data["routes"]).first
      raise HttpJson::Error, "OpenRouteService found no driving route between those places" unless r && r["geometry"].is_a?(String)

      points = oriented(Geo::Polyline.decode(r["geometry"]), from)
      {
        "encoded_polyline" => Geo::Polyline.encode(points),
        "distance_m" => r.dig("summary", "distance").to_f.round,
        "duration_s" => r.dig("summary", "duration").to_f.round,
        "start" => { "lat" => points.first[0], "lng" => points.first[1] },
        "end" => { "lat" => points.last[0], "lng" => points.last[1] },
        "source" => SOURCE,
        "fetched_at" => Time.current.utc.iso8601
      }
    end

    # One origin to many destinations; returns { dest_index => { meters:, seconds: } }
    def matrix(origin:, destinations:)
      return {} if destinations.empty?

      locations = [ origin, *destinations ].map { |p| [ p[:lng].to_f, p[:lat].to_f ] }
      data = HttpJson.post(MATRIX_URL, body: {
        locations: locations,
        sources: [ 0 ],
        destinations: (1..destinations.size).to_a,
        metrics: %w[distance duration],
        units: "m"
      }, headers: auth, label: "OpenRouteService matrix")
      dists = Array(data.dig("distances", 0))
      times = Array(data.dig("durations", 0))
      destinations.each_index.each_with_object({}) do |i, out|
        next if dists[i].nil? || times[i].nil? # unroutable pair

        out[i] = { meters: dists[i].to_f, seconds: times[i].to_f }
      end
    end

    # Free-text place -> { lat:, lng:, label: } (U.S. only), or nil when nothing matches.
    def geocode(text, near: nil)
      params = { text: text.to_s.first(200), size: 1, "boundary.country" => "US" }
      params.merge!("focus.point.lat" => near[:lat], "focus.point.lon" => near[:lng]) if near
      data = HttpJson.get("#{GEOCODE_URL}?#{URI.encode_www_form(params)}", headers: auth, label: "OpenRouteService geocoding")
      f = Array(data["features"]).first or return nil
      lng, lat = f.dig("geometry", "coordinates")
      return nil unless lat && lng

      { lat: lat.to_f, lng: lng.to_f, label: f.dig("properties", "label") }
    end

    # Partial text -> up to `size` suggestions [{ label:, lat:, lng: }] (U.S. only), for type-ahead.
    # Pelias /autocomplete is built for this: it matches prefixes ("orla" -> Orlando).
    def autocomplete(text, near: nil, size: 6)
      params = { text: text.to_s.first(200), size: size, "boundary.country" => "US" }
      params.merge!("focus.point.lat" => near[:lat], "focus.point.lon" => near[:lng]) if near
      data = HttpJson.get("#{AUTOCOMPLETE_URL}?#{URI.encode_www_form(params)}", headers: auth, timeout: 8,
                                                                              label: "OpenRouteService autocomplete")
      Array(data["features"]).filter_map do |f|
        lng, lat = f.dig("geometry", "coordinates")
        label = f.dig("properties", "label")
        next unless lat && lng && label.present?

        { label: label, lat: lat.to_f, lng: lng.to_f }
      end.uniq { |p| p[:label] }
    end

    private

    # The key goes in a header so it never appears in URLs or request logs.
    def auth
      { "Authorization" => @api_key.to_s, "Accept" => "application/json" }
    end

    def resolve(p)
      return { lat: p[:lat].to_f, lng: p[:lng].to_f } if p[:lat].present? && p[:lng].present?

      geocode(p[:address]) or raise HttpJson::Error.new("Couldn't find “#{p[:address].to_s.first(80)}” on the map. Try a city and state.", status: 422)
    end

    # Standard polyline order is lat,lng. If the first decoded point is much closer to
    # the start when read as lng,lat, the geometry was encoded the other way round.
    def oriented(points, from)
      return points if points.empty?

      a = Geo.haversine_m(points.first[0], points.first[1], from[:lat], from[:lng])
      b = Geo.haversine_m(points.first[1], points.first[0], from[:lat], from[:lng])
      b < a ? points.map(&:reverse) : points
    end
  end
end
