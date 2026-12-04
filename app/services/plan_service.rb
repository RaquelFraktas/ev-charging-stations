# Produces a plan for a trip from the current position and battery.
class PlanService
  REROUTE_THRESHOLD_M = 8_000
  MATRIX_BACKUP_CANDIDATES = 10

  def initialize(trip:, params:, preferences: nil)
    @trip = trip
    @params = params
    @preferences = preferences
    @notices = []
  end

  def call
    position = resolve_position
    inputs = Planner.build_inputs(@params)

    plan = run(position, inputs)
    plan = verify_backup_leg(plan, position, inputs) if @trip.mode == "live" && plan[:primary] && plan[:backup]

    plan.merge(
      position: position,
      notices: @notices,
      checked_at: Time.current.utc.iso8601
    )
  end

  private

  def run(position, inputs, pair_distances = {})
    Planner.new(route_line: @trip.route_line, stations: @trip.station_objects, position: position,
                inputs: inputs, pair_distances: pair_distances, preferences: @preferences).call
  end

  def resolve_position
    line = @trip.route_line
    if @params[:offset_m].present? # demo "simulate progress"
      offset = @params[:offset_m].to_f.clamp(0, line.road_distance_m)
      lat, lng = line.point_at(offset)
      return { offset_m: offset, off_route_m: 0, lat: lat, lng: lng, source: "simulated" }
    end
    lat, lng = typed_location if @params[:lat].blank? && @params[:location_label].present?
    lat ||= @params[:lat].presence&.to_f
    lng ||= @params[:lng].presence&.to_f
    return { offset_m: 0, off_route_m: 0, lat: line.points.first[0], lng: line.points.first[1], source: "trip_origin" } if lat.nil? || lng.nil?

    proj = line.project(lat, lng)
    if proj[:off_route_m] > REROUTE_THRESHOLD_M
      if @trip.mode == "live"
        TripBuilder.reroute!(@trip, lat: lat, lng: lng)
        @notices << "You were #{Geo.miles(proj[:off_route_m]).round} mi from the planned route, so we re-routed from your location."
        return { offset_m: 0, off_route_m: 0, lat: lat, lng: lng, source: "rerouted" }
      end
      @notices << "Your location is #{Geo.miles(proj[:off_route_m]).round} mi from the demo route; snapped to the nearest route point."
      return { offset_m: proj[:offset_m], off_route_m: 0, lat: proj[:lat], lng: proj[:lng], source: "snapped" }
    end
    { offset_m: proj[:offset_m], off_route_m: proj[:off_route_m], lat: lat, lng: lng, source: "device" }
  end

  # A typed "we're near ..." when GPS is unavailable. Live mode looks it up with
  # OpenRouteService geocoding (biased toward the route start); demo can't geocode.
  def typed_location
    if @trip.mode != "live"
      @notices << "Demo mode can't look up typed places; use the 'simulate progress' slider instead."
      return nil
    end
    first = @trip.route_line.points.first
    place = Routing::OrsClient.new.geocode(@params[:location_label], near: { lat: first[0], lng: first[1] })
    unless place
      @notices << "Couldn't find “#{@params[:location_label].to_s.first(80)}”. Try a town and state, or a highway exit."
      return nil
    end
    @notices << "Using typed location: #{place[:label] || @params[:location_label]}."
    [ place[:lat], place[:lng] ]
  end

  # Replace the along-route estimate for primary -> backup with measured driving
  # distances. If that changes which primary wins, measure once more for the new one.
  def verify_backup_leg(plan, position, inputs)
    pairs = {}
    2.times do
      pairs.merge!(measure_pairs(plan))
      rerun = run(position, inputs, pairs)
      same_primary = rerun[:primary] && rerun[:primary][:id] == plan[:primary][:id]
      plan = rerun
      break if same_primary || plan[:primary].nil?
    end
    plan
  rescue HttpJson::Error => e
    @notices << "Couldn't measure the primary→backup drive (#{e.message}); using an along-route estimate."
    plan
  end

  def measure_pairs(plan)
    primary = plan[:primary]
    candidates = plan[:dc_stations].select { |s| s[:eligible] && s[:id] != primary[:id] }
                                    .sort_by { |s| (s[:route][:offset_m] - primary[:route][:offset_m]).abs }
                                    .first(MATRIX_BACKUP_CANDIDATES)
    measured = Routing::OrsClient.new.matrix(
      origin: { lat: primary[:lat], lng: primary[:lng] },
      destinations: candidates.map { |s| { lat: s[:lat], lng: s[:lng] } }
    )
    measured.to_h { |i, m| [ [ primary[:id], candidates[i][:id] ], m ] }
  end
end
