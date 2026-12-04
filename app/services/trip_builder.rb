# Builds a Trip: driving route + compatible stations placed along it.
class TripBuilder
  AFDC_DC_RADIUS_MI = 2.0
  AFDC_L2_RADIUS_MI = 1.0

  def self.live_available?
    Routing::OrsClient.configured?
  end

  # origin/destination: { label:, lat:, lng: } (lat/lng optional; label used as address)
  def initialize(mode:, origin:, destination:)
    @mode = mode
    @origin = origin
    @destination = destination
  end

  def call
    trip = Trip.new(mode: @mode, origin_label: @origin[:label], destination_label: @destination[:label],
                    origin: @origin.slice(:lat, :lng), destination: @destination.slice(:lat, :lng))
    @mode == "live" ? build_live(trip) : build_demo(trip)
    trip.save!
    trip
  end

  # Re-route from a new position to the same destination (live mode).
  def self.reroute!(trip, lat:, lng:)
    builder = new(mode: "live", origin: { label: "Current location", lat: lat, lng: lng },
                  destination: { label: trip.destination_label, **trip.destination.symbolize_keys })
    fresh = Trip.new(mode: "live", origin_label: "Current location", destination_label: trip.destination_label,
                     origin: { lat: lat, lng: lng }, destination: trip.destination)
    builder.send(:build_live, fresh)
    trip.update!(origin_label: fresh.origin_label, origin: fresh.origin, route: fresh.route,
                 stations: fresh.stations, warnings: fresh.warnings)
    trip.instance_variable_set(:@route_line, nil)
    trip
  end

  private

  def build_demo(trip)
    trip.route = Demo::Fixtures.route
    stations, warnings = Demo::Fixtures.stations(trip.route_line)
    trip.stations = stations
    trip.warnings = [
      "DEMO MODE: fictional stations and a fixed NYC → Orlando route. Not for real navigation.",
      *(@destination[:label].to_s.match?(/orlando/i) ? [] : [ "Demo mode ignores the destination you typed (#{@destination[:label]}) and uses Orlando, FL." ]),
      *warnings
    ]
  end

  # Live: OpenRouteService route + AFDC stations (both free). AFDC has no live port
  # availability, so stations show "availability unknown".
  def build_live(trip)
    route = Routing::OrsClient.new.route(origin: point(@origin), destination: point(@destination))
    trip.route = route
    trip.origin = route["start"]
    trip.destination = route["end"]
    line = trip.route_line

    client = Stations::AfdcClient.new
    raw = client.along(line, level: "dc_fast", distance_mi: AFDC_DC_RADIUS_MI, limit: "all") +
          client.along(line, level: "2", distance_mi: AFDC_L2_RADIUS_MI, limit: 200)
    # A site with both DC and Level 2 comes back from both searches.
    stations = raw.filter_map { |s| Stations::AfdcClient.normalize(s, line) }.uniq { |s| s[:id] }

    warnings = []
    nacs_only = stations.count { |s| s[:nacs_only] }
    warnings << "Left out #{nacs_only} NACS-only site#{"s" unless nacs_only == 1} (no CCS1 ports listed)." if nacs_only.positive?
    warnings << "No live port availability on the free data sources: check the network's app before you commit to a stop."
    warnings << "AFDC is using the shared DEMO_KEY, which is rate limited. Add a free AFDC_API_KEY." if ENV["AFDC_API_KEY"].blank?
    trip.stations = stations.reject { |s| s[:nacs_only] || s[:category].nil? }.map { |s| s.except(:nacs_only) }
    trip.warnings = warnings
  end

  def point(p)
    p[:lat].present? && p[:lng].present? ? { lat: p[:lat], lng: p[:lng] } : { address: p[:label] }
  end
end
