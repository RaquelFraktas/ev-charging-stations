module Demo
  # Fixture data for demo mode. The route roughly follows I-95 / I-4 from New York
  # City to Orlando. Every station is FICTIONAL: names, networks, addresses, and
  # availability are invented to exercise the planner (including all availability
  # states and a sparse stretch in South Carolina). Do not use for real navigation.
  module Fixtures
    AS_OF = "2026-12-03T14:05:00Z".freeze

    ROUTE_POINTS = [
      [ 40.7128, -74.0060 ], [ 40.7267, -74.0410 ], [ 40.6900, -74.1600 ], [ 40.5200, -74.4000 ],
      [ 40.4300, -74.4100 ], [ 40.3100, -74.5000 ], [ 40.1600, -74.7000 ], [ 39.9500, -74.9000 ],
      [ 39.6900, -75.5200 ], [ 39.6500, -75.7300 ], [ 39.6000, -75.9500 ], [ 39.5100, -76.1600 ],
      [ 39.3800, -76.4500 ], [ 39.2800, -76.6200 ], [ 39.1000, -76.8500 ], [ 38.9500, -76.9500 ],
      [ 38.7800, -77.1800 ], [ 38.6500, -77.2800 ], [ 38.4200, -77.4100 ], [ 38.2900, -77.5200 ],
      [ 37.7500, -77.4700 ], [ 37.5400, -77.4300 ], [ 37.2200, -77.4000 ], [ 36.6900, -77.5400 ],
      [ 36.4600, -77.6500 ], [ 35.9400, -77.7900 ], [ 35.7200, -77.9500 ], [ 35.5100, -78.3400 ],
      [ 35.3100, -78.6100 ], [ 35.0500, -78.8800 ], [ 34.6200, -79.0100 ], [ 34.4200, -79.3700 ],
      [ 34.1900, -79.7600 ], [ 33.6900, -80.2100 ], [ 33.4800, -80.4800 ], [ 33.1900, -80.5600 ],
      [ 32.9000, -80.6700 ], [ 32.6200, -80.8700 ], [ 32.2900, -81.0800 ], [ 32.0800, -81.2900 ],
      [ 31.9300, -81.3000 ], [ 31.3700, -81.4300 ], [ 31.1500, -81.5000 ], [ 30.8000, -81.6600 ],
      [ 30.6300, -81.6000 ], [ 30.3300, -81.6600 ], [ 29.9300, -81.4100 ], [ 29.5800, -81.2200 ],
      [ 29.1800, -81.0900 ], [ 29.0000, -81.2700 ], [ 28.8000, -81.3200 ], [ 28.6600, -81.3900 ],
      [ 28.5400, -81.3800 ]
    ].freeze
    ROUTE_DISTANCE_M = 1_722_000 # ~1,070 mi, typical NYC -> Orlando driving distance
    ROUTE_DURATION_S = 58_200 # ~16 h 10 min without stops

    NETWORKS = {
      "voltway" => { name: "VoltWay (demo)", web: nil },
      "chargelane" => { name: "ChargeLane (demo)", web: nil },
      "openplug" => { name: "OpenPlug (demo)", web: nil },
      "roadamp" => { name: "RoadAmp (demo)", web: nil }
    }.freeze

    # [key, name, near, lat, lng, spur_mi, network, ccs_ports, kw, availability, extras]
    # availability: [available, out_of_service] or nil for "not reported"
    DC = [
      [ "nwk", "Port Newark Plaza", "Newark, NJ", 40.6935, -74.1550, 0.6, "voltway", 4, 150, [ 2, 0 ], { restroom: true, credit: true } ],
      [ "edi", "Raritan Service Area", "Edison, NJ", 40.5230, -74.3950, 0.2, "chargelane", 6, 350, [ 5, 0 ], { restroom: true, credit: true, hours: "24 hours daily" } ],
      [ "crn", "Cranbury Commons", "Cranbury, NJ", 40.3150, -74.4950, 1.4, "openplug", 2, 62.5, nil, {} ],
      [ "mtl", "Mount Laurel Market", "Mount Laurel, NJ", 39.9550, -74.8950, 0.8, "voltway", 4, 150, [ 0, 0 ], { restroom: true, credit: true } ],
      [ "dmb", "Delaware Welcome Center", "New Castle, DE", 39.6880, -75.5250, 0.3, "chargelane", 8, 350, [ 6, 1 ], { restroom: true, credit: true, nfc: true, hours: "24 hours daily" } ],
      [ "nem", "North East Travel Plaza", "North East, MD", 39.6020, -75.9450, 0.5, "roadamp", 4, 150, [ 3, 0 ], { restroom: true } ],
      [ "abd", "Aberdeen Crossing", "Aberdeen, MD", 39.5120, -76.1550, 1.1, "openplug", 2, 50, [ 0, 2 ], {} ],
      [ "wmr", "White Marsh Mall Garage", "White Marsh, MD", 39.3830, -76.4450, 1.8, "voltway", 6, 150, nil, { restricted: "Mall customers only", hours: "Mall hours" } ],
      [ "lau", "Laurel Park & Charge", "Laurel, MD", 39.1020, -76.8450, 0.9, "chargelane", 4, 350, [ 1, 0 ], { credit: true } ],
      [ "spf", "Springfield Town Center", "Springfield, VA", 38.7830, -77.1750, 1.2, "voltway", 8, 150, [ 4, 0 ], { restroom: true, credit: true } ],
      [ "stf", "Stafford Courthouse Rd", "Stafford, VA", 38.4230, -77.4050, 0.7, "roadamp", 4, 150, [ 2, 1 ], { restroom: true } ],
      [ "fbg", "Fredericksburg Gateway", "Fredericksburg, VA", 38.2930, -77.5150, 0.6, "chargelane", 6, 350, [ 4, 0 ], { restroom: true, credit: true } ],
      [ "ash", "Ashland Station", "Ashland, VA", 37.7530, -77.4650, 0.9, "openplug", 2, 50, nil, {} ],
      [ "ric", "Richmond Southside Hub", "Richmond, VA", 37.5430, -77.4250, 1.0, "voltway", 6, 150, [ 3, 0 ], { restroom: true, credit: true } ],
      [ "ric2", "Richmond Southside Hub — East Lot", "Richmond, VA", 37.5440, -77.4245, 1.0, "roadamp", 2, 75, [ 2, 0 ], {} ],
      [ "emp", "Emporia Travel Center", "Emporia, VA", 36.6930, -77.5350, 0.4, "chargelane", 4, 350, [ 3, 0 ], { restroom: true, credit: true, hours: "24 hours daily" } ],
      [ "rrp", "Roanoke Rapids Outlets", "Roanoke Rapids, NC", 36.4630, -77.6450, 1.5, "roadamp", 4, 150, nil, { restroom: true } ],
      [ "rmt", "Rocky Mount Rest Stop", "Rocky Mount, NC", 35.9430, -77.7850, 0.3, "voltway", 4, 150, [ 1, 0 ], { restroom: true, credit: true } ],
      [ "wil", "Wilson Crossroads", "Wilson, NC", 35.7230, -77.9450, 0.8, "openplug", 2, 50, [ 1, 0 ], {} ],
      [ "slm", "Selma Outlet Center", "Selma, NC", 35.5130, -78.3350, 0.6, "chargelane", 6, 350, [ 5, 0 ], { restroom: true, credit: true, nfc: true } ],
      [ "dun", "Dunn Exit 73", "Dunn, NC", 35.3130, -78.6050, 0.4, "roadamp", 2, 150, [ 0, 0 ], {} ],
      [ "fay", "Fayetteville Skibo Rd", "Fayetteville, NC", 35.0530, -78.8750, 2.2, "voltway", 6, 150, [ 3, 0 ], { restroom: true, credit: true } ],
      [ "lum", "Lumberton Exit 20", "Lumberton, NC", 34.6230, -79.0050, 0.5, "chargelane", 4, 350, [ 2, 0 ], { restroom: true, credit: true } ],
      [ "dil", "Dillon Welcome Plaza", "Dillon, SC", 34.4230, -79.3650, 0.4, "voltway", 4, 150, [ 3, 0 ], { restroom: true, credit: true } ],
      [ "flo", "Florence I-95/I-20 Hub", "Florence, SC", 34.1930, -79.7550, 0.6, "chargelane", 6, 350, [ 4, 0 ], { restroom: true, credit: true, hours: "24 hours daily" } ],
      [ "man", "Manning Exit 119", "Manning, SC", 33.6930, -80.2050, 0.5, "openplug", 2, 50, [ 1, 0 ], {} ],
      # deliberate ~160 mi gap with no compatible fast chargers until Hardeeville
      [ "hdv", "Hardeeville Gateway", "Hardeeville, SC", 32.2930, -81.0750, 0.5, "chargelane", 6, 350, [ 4, 0 ], { restroom: true, credit: true } ],
      [ "sav", "Savannah Pooler Pkwy", "Pooler, GA", 32.0830, -81.2850, 1.3, "voltway", 6, 150, [ 2, 0 ], { restroom: true, credit: true } ],
      [ "dar", "Darien Outlets", "Darien, GA", 31.3730, -81.4250, 0.6, "roadamp", 4, 150, nil, { restroom: true } ],
      [ "bru", "Brunswick Exit 36", "Brunswick, GA", 31.1530, -81.4950, 0.9, "chargelane", 4, 350, [ 3, 0 ], { restroom: true, credit: true } ],
      [ "kng", "Kingsland Exit 3", "Kingsland, GA", 30.8030, -81.6550, 0.4, "voltway", 4, 150, [ 2, 0 ], { credit: true } ],
      [ "jax", "Jacksonville Southside", "Jacksonville, FL", 30.3330, -81.6550, 1.6, "chargelane", 8, 350, [ 6, 0 ], { restroom: true, credit: true, nfc: true } ],
      [ "sta", "St. Augustine SR-16", "St. Augustine, FL", 29.9330, -81.4050, 0.7, "voltway", 4, 150, [ 2, 0 ], { restroom: true, credit: true } ],
      [ "pmc", "Palm Coast Pkwy", "Palm Coast, FL", 29.5830, -81.2150, 0.8, "roadamp", 4, 150, [ 1, 0 ], { restroom: true } ],
      [ "dyt", "Daytona I-4 Junction", "Daytona Beach, FL", 29.1830, -81.0850, 1.0, "chargelane", 6, 350, [ 4, 0 ], { restroom: true, credit: true } ],
      [ "snf", "Sanford Rinehart Rd", "Sanford, FL", 28.8030, -81.3150, 1.2, "voltway", 6, 150, [ 3, 0 ], { restroom: true, credit: true } ]
    ].freeze

    # Separate cases: temporarily unavailable station, and a NACS-only site (filtered out by default).
    SPECIAL = [
      [ "hwd", "Ladysmith Rest Area (closed for repairs)", "Fredericksburg, VA", 38.1200, -77.5000, 0.2, "voltway", 4, 150, nil, { temporarily_unavailable: true } ],
      [ "nacs", "Lumberton NACS-only Lot", "Lumberton, NC", 34.6250, -79.0080, 0.4, "roadamp", 0, 250, nil, { nacs_ports: 8 } ]
    ].freeze

    # [key, name, near, lat, lng, spur_mi, network, j1772_ports, kw, availability, extras]
    L2 = [
      [ "l2-phl", "Bordentown Library Lot", "Bordentown, NJ", 40.1620, -74.6950, 1.0, "openplug", 4, 7.2, nil, { hours: "Dawn to dusk" } ],
      [ "l2-bwi", "Laurel Hotel Garage", "Laurel, MD", 39.1040, -76.8420, 0.8, "voltway", 6, 6.6, [ 3, 0 ], { restricted: "Hotel guests only" } ],
      [ "l2-rva", "Petersburg Old Towne Lot", "Petersburg, VA", 37.2230, -77.3950, 1.1, "openplug", 4, 7.2, nil, {} ],
      [ "l2-fay", "Fayetteville Hotel Row", "Fayetteville, NC", 35.0550, -78.8720, 1.8, "roadamp", 4, 11.5, [ 2, 0 ], { restroom: true } ],
      [ "l2-wal", "Walterboro Town Square", "Walterboro, SC", 32.9030, -80.6650, 1.0, "openplug", 2, 7.2, nil, {} ],
      [ "l2-sav", "Savannah Historic District Garage", "Savannah, GA", 32.0780, -81.0900, 9.5, "voltway", 8, 7.2, [ 5, 0 ], { hours: "24 hours daily", credit: true } ],
      [ "l2-jax", "Jacksonville Riverside Lot", "Jacksonville, FL", 30.3200, -81.6800, 2.0, "openplug", 6, 7.2, nil, {} ]
    ].freeze

    module_function

    def route
      {
        "encoded_polyline" => Geo::Polyline.encode(ROUTE_POINTS),
        "distance_m" => ROUTE_DISTANCE_M,
        "duration_s" => ROUTE_DURATION_S,
        "source" => "Demo fixture (approximate I-95 / I-4 path)",
        "fetched_at" => AS_OF
      }
    end

    # Returns [stations, warnings] with stations placed on the route line.
    def stations(route_line)
      dc = (DC + SPECIAL).map { |row| build(row, "dc", route_line) }
      l2 = L2.map { |row| build(row, "l2", route_line) }
      nacs_only, kept = dc.partition { |s| s[:nacs_only] }
      warnings = nacs_only.map { |s| "Left out #{s[:name]}: NACS-only (no CCS1 ports)." }
      [ kept.map { |s| s.except(:nacs_only) } + l2, warnings ]
    end

    def build(row, category, route_line)
      key, name, near, lat, lng, spur_mi, net_key, ports, kw, avail, extras = row
      net = NETWORKS.fetch(net_key)
      projected = route_line.project(lat, lng)
      spur_m = spur_mi * Geo::METERS_PER_MILE
      connector_type = category == "dc" ? "CCS1" : "J1772"
      connectors = []
      if ports.positive?
        connectors << {
          type: connector_type, max_kw: kw, count: ports, count_exact: true,
          available_count: avail&.first, out_of_service_count: avail&.last,
          availability_updated_at: avail ? AS_OF : nil, source: "Demo fixture"
        }
      end
      connectors << { type: "NACS", max_kw: kw, count: extras[:nacs_ports], count_exact: true, source: "Demo fixture" } if extras[:nacs_ports]

      {
        id: "demo:#{key}",
        name: "#{name} (demo)",
        network: net[:name],
        address: "Fixture location near #{near} (not a real address)",
        lat: lat, lng: lng,
        category: category,
        nacs_only: extras[:nacs_ports].present? && ports.zero?,
        connectors: connectors,
        station_status: extras[:temporarily_unavailable] ?
          { code: "temporarily_unavailable", label: "Temporarily unavailable", source: "Demo fixture" } :
          { code: "operational", label: "Operational", source: "Demo fixture" },
        access: {
          public: true,
          restricted: extras[:restricted].present?,
          detail: extras[:restricted],
          source: "Demo fixture"
        },
        hours: { text: extras[:hours], open_now: nil, source: extras[:hours] ? "Demo fixture" : nil },
        payment: {
          accepts_credit: extras[:credit],
          accepts_debit: extras[:credit],
          accepts_nfc: extras[:nfc],
          cash_only: nil,
          cards: nil,
          pricing: nil,
          instructions: nil,
          source: extras[:credit] || extras[:nfc] ? "Demo fixture" : nil
        },
        amenities: { restroom: extras[:restroom], source: extras.key?(:restroom) ? "Demo fixture" : nil },
        links: { operator: net[:web], plugshare: nil },
        sources: [ { name: "Demo fixture", id: key, url: nil, as_of: AS_OF } ],
        route: {
          offset_m: projected[:offset_m].round,
          spur_m: spur_m.round,
          spur_s: (spur_m / 13.4).round, # ~30 mph on local roads
          method: "fixture"
        }
      }
    end
  end
end
