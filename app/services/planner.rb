# Picks the next charging stop and a backup from stations already placed on the
# route. Pure computation: no network calls. Everything is an estimate built from
# driving distance and the user's working-range assumption.
#
# Station positions are expressed in the route frame:
#   route.offset_m - road meters from route start to where you leave the route
#   route.spur_m   - one-way road meters from the route to the station
#   route.spur_s   - one-way seconds for that spur
# Distance from here to a station = (offset - here) + spur (+ any gap between us and the route).
# Distance primary -> backup      = spur_p + |offset_b - offset_p| + spur_b (unless a measured value is supplied).
class Planner
  SITE_RADIUS_M = 250 # stations closer than this are treated as the same site
  CHARGE_WINDOW_PCT = 30 # prefer stops reached with reserve..reserve+30% left
  OFF_ROUTE_ROAD_FACTOR = 1.3 # straight-line -> road distance when we're off the route
  BEHIND_TOLERANCE_M = 1_000

  Inputs = Struct.new(:battery_pct, :reserve_pct, :backup_floor_pct, :range_miles, :max_kw, keyword_init: true) do
    def pct_for(meters)
      Geo.miles(meters) / range_miles * 100.0
    end
  end

  def self.build_inputs(params = {})
    Inputs.new(
      battery_pct: (params[:battery_pct] || VehicleProfile::DEFAULT_BATTERY_PCT).to_f.clamp(0, 100),
      reserve_pct: (params[:reserve_pct] || VehicleProfile::DEFAULT_RESERVE_PCT).to_f.clamp(0, 90),
      backup_floor_pct: (params[:backup_floor_pct] || params[:reserve_pct] || VehicleProfile::DEFAULT_BACKUP_FLOOR_PCT).to_f.clamp(0, 90),
      range_miles: (params[:range_miles] || VehicleProfile::DEFAULT_WORKING_RANGE_MILES).to_f.clamp(50, 400),
      max_kw: VehicleProfile::MAX_DC_KW
    )
  end

  # route_line: Geo::RouteLine; stations: normalized station hashes (symbol keys)
  # position: { offset_m:, off_route_m: }
  # pair_distances: { [primary_id, backup_id] => { meters:, seconds: } } measured by a routing API
  # preferences: optional hash from Ai::StopAssistant (see Preferences::SCHEMA); applied only to
  # the primary choice. Backups still come from every eligible station.
  def initialize(route_line:, stations:, position:, inputs:, pair_distances: {}, preferences: nil)
    @preferences = preferences
    @route = route_line
    @stations = stations
    @here = position[:offset_m].to_f
    @gap_m = position[:off_route_m].to_f * OFF_ROUTE_ROAD_FACTOR
    @inputs = inputs
    @pair_distances = pair_distances
  end

  def call
    ahead = @stations.select { |s| s.dig(:route, :offset_m).to_f >= @here - BEHIND_TOLERANCE_M }
    views = ahead.map { |s| view_for(s) }.sort_by { |v| v[:route][:offset_m] }
    dc = views.select { |v| v[:category] == "dc" }
    l2 = views.select { |v| v[:category] == "l2" }

    choice = choose(dc)
    {
      inputs: @inputs.to_h,
      destination: destination_summary,
      primary: choice[:primary],
      backup: choice[:backup],
      backup_status: choice[:backup_status],
      headline: choice[:headline],
      notes: choice[:notes],
      alternatives: choice[:alternatives] || [],
      dc_stations: dc,
      l2_stations: l2
    }
  end

  private

  def destination_summary
    meters = (@route.road_distance_m - @here).clamp(0, Float::INFINITY) + @gap_m
    arrival = @inputs.battery_pct - @inputs.pct_for(meters)
    {
      miles_remaining: Geo.miles(meters).round(1),
      minutes_remaining: (@route.seconds_for(meters) / 60).round,
      arrival_pct: arrival.round(1),
      reachable_with_reserve: arrival >= @inputs.reserve_pct
    }
  end

  def view_for(station)
    route = station[:route]
    along = (route[:offset_m].to_f - @here).clamp(0, Float::INFINITY)
    meters = along + route[:spur_m].to_f + @gap_m
    seconds = @route.seconds_for(along + @gap_m) + route[:spur_s].to_f
    arrival = @inputs.battery_pct - @inputs.pct_for(meters)

    compatible = compatible_summary(station)
    availability = Stations::Availability.summarize(compatible[:connectors])
    eligibility = eligibility(station, compatible, availability)

    station.merge(
      compatible: compatible.except(:connectors),
      availability: availability,
      eligible: eligibility.nil?,
      ineligible_reason: eligibility,
      leg: {
        miles_from_here: Geo.miles(meters).round(1),
        minutes_from_here: (seconds / 60).round,
        extra_miles: Geo.miles(route[:spur_m].to_f * 2).round(1),
        extra_minutes: (route[:spur_s].to_f * 2 / 60).round(1),
        arrival_pct: arrival.round(1),
        reachable: arrival >= @inputs.reserve_pct
      },
      directions_url: Geo.directions_url(station[:lat], station[:lng])
    )
  end

  def compatible_summary(station)
    wanted = station[:category] == "dc" ? VehicleProfile::DC_CONNECTOR : VehicleProfile::AC_CONNECTOR
    connectors = Array(station[:connectors]).select { |c| c[:type] == wanted }
    max_kw = connectors.map { |c| c[:max_kw] }.compact.max
    {
      connector: wanted,
      ports: connectors.sum { |c| c[:count].to_i },
      ports_exact: connectors.all? { |c| c.fetch(:count_exact, true) },
      max_kw: max_kw,
      effective_kw: max_kw && (station[:category] == "dc" ? [ max_kw, @inputs.max_kw ].min : max_kw),
      connectors: connectors
    }
  end

  # nil when the station may be recommended; otherwise a short reason.
  def eligibility(station, compatible, availability)
    status = station.dig(:station_status, :code)
    return "Station reported #{station.dig(:station_status, :label)&.downcase}" if %w[temporarily_unavailable closed].include?(status)
    return "No #{compatible[:connector]} ports listed" if compatible[:ports].zero?
    return "All compatible ports reported out of service" if availability[:status] == "out_of_service"
    return "Not open to the public" if station.dig(:access, :public) == false
    return "Restricted access: #{station.dig(:access, :detail) || "see listing"}" if station.dig(:access, :restricted) == true

    nil
  end

  # Lower is better, in rough "minutes" so the factors are comparable:
  # added driving time, port count, charging speed up to the car's cap, live availability.
  def cost(view)
    c = view[:compatible]
    ports = [ c[:ports], 1 ].max
    kw = c[:effective_kw] || 50 # unknown speed: assume a mediocre 50 kW
    view[:leg][:extra_minutes].to_f +
      10.0 / ports +
      (@inputs.max_kw - kw) / @inputs.max_kw.to_f * 20 +
      { "available" => 0, "unknown" => 3, "occupied" => 8 }.fetch(view[:availability][:status], 3)
  end

  def reason_for(view)
    c = view[:compatible]
    parts = []
    extra = view[:leg][:extra_minutes]
    parts << (extra < 1 ? "right on the route" : "+#{extra.round} min off route")
    parts << "#{c[:ports]} #{c[:connector]} port#{"s" unless c[:ports] == 1}#{" (est.)" unless c[:ports_exact]}"
    parts << if c[:max_kw]
      c[:max_kw] > @inputs.max_kw ? "#{c[:max_kw].round} kW rated (car takes #{@inputs.max_kw})" : "#{c[:max_kw].round} kW rated"
    else
      "power not listed"
    end
    a = view[:availability]
    parts << (a[:status] == "unknown" ? "no live availability" : "#{a[:detail]} when checked")
    parts << "arrive ~#{view[:leg][:arrival_pct].round}% (est.)"
    parts.join(" · ")
  end

  def choose(dc)
    reserve = @inputs.reserve_pct
    candidates = dc.select { |v| v[:eligible] }
    candidates.each { |v| v[:cost] = cost(v).round(1) }
    pool = candidates
    pref_notes = []
    if @preferences
      candidates.each { |v| v[:preference_check] = Preferences.check(v, @preferences) }
      filtered = candidates.reject { |v| Preferences.excluded?(v[:preference_check]) }
      filtered.each { |v| v[:cost] = (v[:cost] + Preferences.penalty(v[:preference_check])).round(1) }
      if filtered.any? { |v| v[:leg][:reachable] }
        pool = filtered
      else
        pref_notes << "No reachable station meets every required preference; showing the standard pick."
      end
    end
    reachable = pool.select { |v| v[:leg][:reachable] }

    if reachable.empty?
      nearest = candidates.first(3).map { |v| v[:name] }
      return {
        primary: nil, backup: nil, backup_status: "none",
        headline: "No compatible DC fast charger is reachable with a #{reserve.round}% reserve under current assumptions.",
        notes: nearest.any? ? [ "Closest compatible stations ahead: #{nearest.join(", ")}. Check arrival estimates in the list." ] : [ "No compatible DC fast chargers found ahead on this route." ]
      }
    end

    in_window, earlier = reachable.partition { |v| v[:leg][:arrival_pct] <= reserve + CHARGE_WINDOW_PCT }
    ordered = in_window.sort_by { |v| v[:cost] } + earlier.sort_by { |v| [ -v[:route][:offset_m], v[:cost] ] }
    @last_ranked = ordered

    notes = []
    fallback = nil
    notes.concat(pref_notes)
    ordered.each do |primary|
      backup, status, rejected = pick_backup(primary, candidates)
      if status == "ok"
        notes.unshift("Earlier stop chosen so a backup stays reachable.") if notes.size > pref_notes.size
        return finish(primary, backup, status, notes)
      end
      fallback ||= [ primary, backup, status ] if status == "same_site_only"
      notes << skip_note(primary, rejected) if notes.size < 3 + pref_notes.size
    end

    if fallback
      notes << "Only backups at the same site as the primary are reachable."
      return finish(*fallback, notes)
    end

    best = ordered.first
    notes.unshift("No reachable backup under current assumptions — even the earliest stops leave no second option within range.")
    finish(best, nil, "none", notes.uniq)
  end

  def finish(primary, backup, status, notes)
    primary = primary.merge(reason: reason_for(primary))
    dest = destination_summary
    headline =
      if dest[:reachable_with_reserve]
        "You can likely reach the destination without charging (est. #{dest[:arrival_pct].round}% on arrival). Optional stop: #{primary[:name]}."
      else
        "Charge next at #{primary[:name]} (#{primary[:leg][:miles_from_here].round} mi ahead)."
      end
    alternatives = @preferences ? alternatives_after(primary) : []
    { primary: primary, backup: backup, backup_status: status, headline: headline, notes: notes, alternatives: alternatives }
  end

  def alternatives_after(primary)
    @last_ranked.to_a.reject { |v| v[:id] == primary[:id] }.first(2).map { |v| v.merge(reason: reason_for(v)) }
  end

  # Backup check: drive here -> primary -> backup assuming zero charge gained at the primary.
  def pick_backup(primary, candidates)
    to_primary_m = meters_from_here(primary)
    options = candidates.reject { |v| v[:id] == primary[:id] }.map do |b|
      leg = pair_leg(primary, b)
      arrival = @inputs.battery_pct - @inputs.pct_for(to_primary_m + leg[:meters])
      same_site = Geo.haversine_m(primary[:lat], primary[:lng], b[:lat], b[:lng]) < SITE_RADIUS_M
      backtrack = b[:route][:offset_m] < primary[:route][:offset_m]
      {
        view: b, leg: leg, arrival: arrival, same_site: same_site,
        score: b[:cost].to_f + (backtrack ? leg[:seconds] / 60.0 : 0)
      }
    end

    ok, too_far = options.partition { |o| o[:arrival] >= @inputs.backup_floor_pct }
    different = ok.reject { |o| o[:same_site] }.min_by { |o| o[:score] }
    same = ok.select { |o| o[:same_site] }.min_by { |o| o[:score] }
    chosen = different || same
    ahead = too_far.reject { |o| o[:view][:route][:offset_m] < primary[:route][:offset_m] }
    rejected = (ahead.presence || too_far).max_by { |o| o[:arrival] }
    return [ nil, "none", rejected ] unless chosen

    b = chosen[:view]
    backup = b.merge(
      reason: reason_for(b),
      via_primary: {
        miles: Geo.miles(chosen[:leg][:meters]).round(1),
        minutes: (chosen[:leg][:seconds] / 60).round,
        method: chosen[:leg][:method],
        arrival_pct: chosen[:arrival].round(1),
        direction: b[:route][:offset_m] < primary[:route][:offset_m] ? "back toward us" : "further along"
      },
      same_site: chosen[:same_site]
    )
    [ backup, different ? "ok" : "same_site_only", rejected ]
  end

  def skip_note(primary, rejected)
    if rejected
      direction = rejected[:view][:route][:offset_m] < primary[:route][:offset_m] ? "back toward us" : "further on"
      "Skipped #{primary[:name]}: if it's full or broken, the best other station (#{rejected[:view][:name]}) " \
        "is #{Geo.miles(rejected[:leg][:meters]).round} mi #{direction} and we'd arrive with ~#{rejected[:arrival].round}% " \
        "(below the #{@inputs.backup_floor_pct.round}% backup floor)."
    else
      "Skipped #{primary[:name]}: no other compatible station is reachable after it."
    end
  end

  def meters_from_here(view)
    (view[:route][:offset_m] - @here).clamp(0, Float::INFINITY) + view[:route][:spur_m].to_f + @gap_m
  end

  def pair_leg(a, b)
    measured = @pair_distances[[ a[:id], b[:id] ]]
    return measured.merge(method: "measured") if measured

    along = (b[:route][:offset_m] - a[:route][:offset_m]).abs
    {
      meters: a[:route][:spur_m].to_f + along + b[:route][:spur_m].to_f,
      seconds: a[:route][:spur_s].to_f + @route.seconds_for(along) + b[:route][:spur_s].to_f,
      method: "estimated_along_route"
    }
  end
end
