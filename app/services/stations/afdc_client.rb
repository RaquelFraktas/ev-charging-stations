module Stations
  # U.S. DOE Alternative Fuels Data Center station API, "nearby route" endpoint.
  # Docs checked 2026-12-03 (host moved from developer.nrel.gov to developer.nlr.gov):
  # https://developer.nlr.gov/docs/transportation/alt-fuel-stations-v1/nearby-route/
  class AfdcClient
    URL = "https://developer.nlr.gov/api/alt-fuel-stations/v1/nearby-route.json".freeze
    MAX_WKT_POINTS = 400

    CONNECTORS = { "J1772COMBO" => "CCS1", "J1772" => "J1772", "TESLA" => "NACS", "CHADEMO" => "CHAdeMO" }.freeze
    CARD_NAMES = {
      "A" => "American Express", "D" => "Discover", "M" => "Mastercard", "V" => "Visa",
      "CREDIT" => "Credit cards", "Debit" => "Debit cards", "Cash" => "Cash", "Checks" => "Checks",
      "APPLE_PAY" => "Apple Pay", "ANDROID_PAY" => "Google Pay", "ACCOUNT_BALANCE" => "Account balance"
    }.freeze
    ACCESS_DETAILS = {
      "CALL" => "Call ahead", "KEY_AFTER_HOURS" => "Card key needed after hours", "KEY_ALWAYS" => "Card key always needed",
      "CREDIT_CARD_AFTER_HOURS" => "Credit card needed after hours", "CREDIT_CARD_ALWAYS" => "Credit card always needed",
      "FLEET" => "Fleet use only", "GOVERNMENT" => "Government use only", "LIMITED_HOURS" => "Limited hours",
      "RESIDENTIAL" => "Residential"
    }.freeze

    def initialize(api_key: ENV["AFDC_API_KEY"].presence || "DEMO_KEY")
      @api_key = api_key
    end

    # level: "dc_fast" or "2"
    def along(route_line, level:, distance_mi:, limit:)
      pts = route_line.points
      step = (pts.size / MAX_WKT_POINTS.to_f).ceil.clamp(1, Float::INFINITY)
      sampled = pts.each_slice(step).map(&:first)
      sampled << pts.last unless sampled.last == pts.last
      wkt = "LINESTRING(#{sampled.map { |lat, lng| format("%.5f %.5f", lng, lat) }.join(", ")})"
      body = {
        route: wkt,
        distance: distance_mi,
        fuel_type: "ELEC",
        ev_charging_level: level,
        ev_connector_type: level == "dc_fast" ? "J1772COMBO,TESLA" : "J1772",
        access: "public",
        status: "E,T",
        limit: limit
      }
      # As of 2026-12-03 the gateway ignores api_key in a POST form body (API_KEY_MISSING);
      # the X-Api-Key header works, and keeps the key out of URLs too.
      data = HttpJson.post(URL, body: body, form: true, headers: { "X-Api-Key" => @api_key }, timeout: 45, label: "AFDC station API")
      Array(data["fuel_stations"])
    end

    def self.normalize(s, route_line)
      lat = s["latitude"]
      lng = s["longitude"]
      return nil unless lat && lng

      connectors, exact = connectors_for(s)
      types = connectors.map { |c| c[:type] }
      category = if types.include?("CCS1") && connectors.any? { |c| c[:type] == "CCS1" && c[:level] == "dc_fast" } then "dc"
      elsif types.include?("J1772") then "l2"
      end
      proj = route_line.project(lat, lng)
      off_m = s["distance"] ? s["distance"].to_f * Geo::METERS_PER_MILE : proj[:off_route_m]
      spur = off_m * Planner::OFF_ROUTE_ROAD_FACTOR
      cards = s["cards_accepted"].to_s.split.map { |c| CARD_NAMES.fetch(c, c) }.presence
      code = s["status_code"]

      {
        id: "afdc:#{s["id"]}",
        name: s["station_name"],
        network: s["ev_network"],
        address: [ s["street_address"], s["city"], [ s["state"], s["zip"] ].compact.join(" ") ].compact_blank.join(", "),
        lat: lat, lng: lng,
        category: category,
        nacs_only: category.nil? && types.include?("NACS"),
        connectors: connectors.map { |c| c.except(:level).merge(count_exact: exact) },
        station_status: code == "T" ?
          { code: "temporarily_unavailable", label: "Temporarily unavailable", source: "AFDC" } :
          { code: "operational", label: "Listed as open (AFDC)", source: "AFDC" },
        access: {
          public: s["access_code"] == "public",
          restricted: s["restricted_access"],
          detail: ACCESS_DETAILS[s["access_detail_code"]],
          source: "AFDC"
        },
        hours: { text: s["access_days_time"].presence, open_now: nil, source: s["access_days_time"].present? ? "AFDC" : nil },
        payment: {
          accepts_credit: nil, accepts_debit: nil, accepts_nfc: nil, cash_only: nil,
          cards: cards,
          pricing: s["ev_pricing"].presence,
          instructions: nil,
          source: cards || s["ev_pricing"].present? ? "AFDC" : nil
        },
        amenities: { restroom: nil, source: nil },
        links: { operator: valid_url(s["ev_network_web"]), plugshare: nil },
        sources: [ {
          name: "AFDC (U.S. DOE)", id: s["id"], url: nil,
          as_of: s["updated_at"], last_confirmed: s["date_last_confirmed"]
        } ],
        route: {
          offset_m: proj[:offset_m].round,
          spur_m: spur.round,
          spur_s: (spur / 13.4).round,
          method: "straight_line_estimate"
        }
      }
    end

    def self.valid_url(url)
      return nil if url.blank?

      uri = URI.parse(url)
      %w[http https].include?(uri.scheme) && uri.host.present? ? url : nil
    rescue URI::InvalidURIError
      nil
    end

    # Per-connector port counts and power from ev_charging_units when present
    # (verified in a live response); otherwise fall back to station totals.
    def self.connectors_for(s)
      units = Array(s["ev_charging_units"])
      if units.any?
        agg = Hash.new { |h, k| h[k] = { count: 0, max_kw: nil } }
        units.each do |u|
          (u["connectors"] || {}).each do |raw, c|
            type = CONNECTORS[raw] or next
            next unless c["port_count"].to_i.positive?

            key = [ type, u["charging_level"] ]
            agg[key][:count] += c["port_count"].to_i
            agg[key][:max_kw] = [ agg[key][:max_kw], c["power_kw"]&.to_f ].compact.max
          end
        end
        list = agg.map { |(type, level), v| { type: type, level: level, max_kw: v[:max_kw], count: v[:count], available_count: nil, out_of_service_count: nil, source: "AFDC" } }
        return [ list, true ] if list.any?
      end

      types = Array(s["ev_connector_types"]).filter_map { |t| CONNECTORS[t] }
      list = []
      if s["ev_dc_fast_num"].to_i.positive?
        dc_types = types & %w[CCS1 NACS CHAdeMO]
        dc_types.each { |t| list << { type: t, level: "dc_fast", max_kw: nil, count: s["ev_dc_fast_num"].to_i, available_count: nil, out_of_service_count: nil, source: "AFDC" } }
      end
      if s["ev_level2_evse_num"].to_i.positive? && types.include?("J1772")
        list << { type: "J1772", level: "2", max_kw: nil, count: s["ev_level2_evse_num"].to_i, available_count: nil, out_of_service_count: nil, source: "AFDC" }
      end
      [ list, false ]
    end
  end
end
