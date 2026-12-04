module Stations
  # Port-level availability for the connector type the car can use. Separate
  # from a station's overall status (open, temporarily unavailable, closed).
  module Availability
    LABELS = {
      "available" => "Available when checked",
      "occupied" => "All compatible ports occupied",
      "out_of_service" => "Reported out of service",
      "unknown" => "Availability unknown"
    }.freeze

    module_function

    # connectors: array of { type:, count:, available_count:, out_of_service_count:, availability_updated_at:, source: }
    def summarize(connectors)
      total = connectors.sum { |c| c[:count].to_i }
      reported = connectors.any? && connectors.all? { |c| !c[:available_count].nil? }
      unless reported && total.positive?
        return { status: "unknown", label: LABELS["unknown"], total: total, available: nil, out_of_service: nil, as_of: nil, source: nil }
      end

      available = connectors.sum { |c| c[:available_count].to_i }
      oos = connectors.sum { |c| c[:out_of_service_count].to_i }
      status =
        if available.positive? then "available"
        elsif oos >= total then "out_of_service"
        else "occupied"
        end
      detail =
        case status
        when "available" then "#{available} of #{total} compatible ports free"
        when "out_of_service" then "all #{total} compatible ports out of service"
        else "0 of #{total} free#{oos.positive? ? " (#{oos} out of service)" : ""}"
        end
      times = connectors.map { |c| c[:availability_updated_at] }.compact
      {
        status: status,
        label: LABELS[status],
        detail: detail,
        total: total,
        available: available,
        out_of_service: oos,
        as_of: times.min,
        source: connectors.map { |c| c[:source] }.compact.first
      }
    end
  end
end
