class Trip < ApplicationRecord
  MODES = %w[demo live].freeze

  validates :mode, inclusion: { in: MODES }
  validates :origin_label, :destination_label, presence: true

  def route_line
    @route_line ||= Geo::RouteLine.new(
      Geo::Polyline.decode(route.fetch("encoded_polyline")),
      road_distance_m: route.fetch("distance_m"),
      duration_s: route.fetch("duration_s")
    )
  end

  def station_objects
    stations.map(&:deep_symbolize_keys)
  end
end
