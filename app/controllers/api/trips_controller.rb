module Api
  class TripsController < ApplicationController
    def create
      mode = params[:mode].to_s == "live" ? "live" : "demo"
      if mode == "live" && !TripBuilder.live_available?
        return render json: { error: "Live mode needs a free ORS_API_KEY (OpenRouteService) on the server. Use demo mode or add the key." }, status: :unprocessable_entity
      end

      origin = place_params(:origin, default_label: "New York, NY")
      destination = place_params(:destination, default_label: "Orlando, FL")
      trip = TripBuilder.new(mode: mode, origin: origin, destination: destination).call
      render json: trip_json(trip), status: :created
    end

    def show
      render json: trip_json(Trip.find(params[:id]))
    end

    def plan
      trip = Trip.find(params[:id])
      result = PlanService.new(trip: trip, params: plan_params).call
      render json: { trip: trip_json(trip), plan: result }
    end

    def ask
      trip = Trip.find(params[:id])
      unless Ai::StopAssistant.available?
        return render json: { error: "AI assistant isn't configured (set ANTHROPIC_API_KEY). The planner works without it." }, status: :unprocessable_entity
      end

      question = params[:question].to_s.strip.first(500)
      return render json: { error: "Type a question first." }, status: :unprocessable_entity if question.blank?

      render json: Ai::StopAssistant.new(plan: nil, trip: trip, plan_params: plan_params).call(question)
    end

    private

    def place_params(key, default_label:)
      p = params.fetch(key, {}).permit(:label, :lat, :lng)
      lat = p[:lat].presence&.to_f
      lng = p[:lng].presence&.to_f
      label = p[:label].to_s.strip.presence || (lat ? "Current location" : default_label)
      { label: label.first(200), lat: lat, lng: lng }.compact
    end

    def plan_params
      p = params.permit(:battery_pct, :reserve_pct, :backup_floor_pct, :range_miles, :lat, :lng, :offset_m, :location_label)
      p.to_h.symbolize_keys
    end

    def trip_json(trip)
      {
        id: trip.id,
        mode: trip.mode,
        origin_label: trip.origin_label,
        destination_label: trip.destination_label,
        route: trip.route.slice("encoded_polyline", "distance_m", "duration_s", "source", "fetched_at"),
        station_count: trip.stations.size,
        warnings: trip.warnings
      }
    end
  end
end
