module Geo
  EARTH_RADIUS_M = 6_371_000.0
  METERS_PER_MILE = 1609.344

  module_function

  def haversine_m(lat1, lng1, lat2, lng2)
    rad = Math::PI / 180
    dlat = (lat2 - lat1) * rad
    dlng = (lng2 - lng1) * rad
    a = Math.sin(dlat / 2)**2 + Math.cos(lat1 * rad) * Math.cos(lat2 * rad) * Math.sin(dlng / 2)**2
    2 * EARTH_RADIUS_M * Math.asin(Math.sqrt(a))
  end

  def miles(meters)
    meters / METERS_PER_MILE
  end

  def directions_url(lat, lng)
    "https://www.google.com/maps/dir/?api=1&destination=#{lat.round(6)},#{lng.round(6)}&travelmode=driving"
  end
end
