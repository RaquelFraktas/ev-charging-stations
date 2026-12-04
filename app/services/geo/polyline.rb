module Geo
  # Encoded polyline algorithm (the common "Google" format, also used by OpenRouteService), precision 1e5.
  module Polyline
    module_function

    def decode(str)
      points = []
      index = 0
      lat = 0
      lng = 0
      while index < str.length
        [ :lat, :lng ].each do |axis|
          result = 0
          shift = 0
          loop do
            b = str.getbyte(index) - 63
            index += 1
            result |= (b & 0x1f) << shift
            shift += 5
            break if b < 0x20
          end
          delta = (result & 1).zero? ? (result >> 1) : ~(result >> 1)
          axis == :lat ? lat += delta : lng += delta
        end
        points << [ lat / 1e5, lng / 1e5 ]
      end
      points
    end

    def encode(points)
      out = +""
      prev_lat = 0
      prev_lng = 0
      points.each do |lat, lng|
        ilat = (lat * 1e5).round
        ilng = (lng * 1e5).round
        out << encode_value(ilat - prev_lat) << encode_value(ilng - prev_lng)
        prev_lat = ilat
        prev_lng = ilng
      end
      out
    end

    def encode_value(value)
      value = value < 0 ? ~(value << 1) : (value << 1)
      out = +""
      while value >= 0x20
        out << ((0x20 | (value & 0x1f)) + 63).chr
        value >>= 5
      end
      out << (value + 63).chr
    end
  end
end
