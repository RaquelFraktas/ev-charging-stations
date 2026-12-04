module Geo
  # A driving route as a polyline, measured in road meters.
  #
  # The polyline's straight-line length is shorter than the road distance the
  # routing API reports, so every offset is scaled by road_distance / polyline_length.
  class RouteLine
    attr_reader :points, :road_distance_m, :duration_s

    def initialize(points, road_distance_m:, duration_s:)
      raise ArgumentError, "route needs at least 2 points" if points.size < 2

      @points = points
      @cumulative = [ 0.0 ]
      points.each_cons(2) do |(a_lat, a_lng), (b_lat, b_lng)|
        @cumulative << @cumulative.last + Geo.haversine_m(a_lat, a_lng, b_lat, b_lng)
      end
      @road_distance_m = road_distance_m.to_f
      @duration_s = duration_s.to_f
      @scale = @cumulative.last.positive? ? @road_distance_m / @cumulative.last : 1.0
    end

    # Nearest point on the route to (lat, lng).
    # Returns { offset_m: road meters from route start, off_route_m: straight-line gap, lat:, lng: }
    def project(lat, lng)
      best = nil
      cos_lat = Math.cos(lat * Math::PI / 180)
      points.each_cons(2).with_index do |((a_lat, a_lng), (b_lat, b_lng)), i|
        # Local equirectangular projection (meters) around the query point.
        ax = (a_lng - lng) * cos_lat * 111_320
        ay = (a_lat - lat) * 110_540
        bx = (b_lng - lng) * cos_lat * 111_320
        by = (b_lat - lat) * 110_540
        dx = bx - ax
        dy = by - ay
        len2 = dx * dx + dy * dy
        t = len2.zero? ? 0.0 : (-(ax * dx + ay * dy) / len2).clamp(0.0, 1.0)
        px = ax + t * dx
        py = ay + t * dy
        dist = Math.sqrt(px * px + py * py)
        next if best && dist >= best[:off_route_m]

        seg_len = @cumulative[i + 1] - @cumulative[i]
        best = {
          off_route_m: dist,
          offset_m: (@cumulative[i] + t * seg_len) * @scale,
          lat: a_lat + t * (b_lat - a_lat),
          lng: a_lng + t * (b_lng - a_lng)
        }
      end
      best
    end

    def point_at(offset_m)
      target = (offset_m / @scale).clamp(0.0, @cumulative.last)
      i = @cumulative.bsearch_index { |c| c >= target } || (@cumulative.size - 1)
      return points[0] if i.zero?

      seg = @cumulative[i] - @cumulative[i - 1]
      t = seg.zero? ? 0.0 : (target - @cumulative[i - 1]) / seg
      a = points[i - 1]
      b = points[i]
      [ a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1]) ]
    end

    # Route points between two road offsets, inclusive of interpolated ends.
    def slice(from_m, to_m)
      from = (from_m / @scale)
      to = (to_m / @scale)
      inner = points.each_with_index.select { |_, i| @cumulative[i] > from && @cumulative[i] < to }.map(&:first)
      [ point_at(from_m), *inner, point_at(to_m) ]
    end

    # Average-speed estimate of driving time to cover a stretch of this route.
    def seconds_for(meters)
      return 0.0 if road_distance_m.zero?

      meters * duration_s / road_distance_m
    end

    def encoded
      Geo::Polyline.encode(points)
    end
  end
end
