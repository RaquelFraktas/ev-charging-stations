module Api
  class ConfigController < ApplicationController
    # Tells the frontend which features are configured. Never returns key values.
    def show
      render json: {
        live_available: TripBuilder.live_available?,
        default_mode: TripBuilder.live_available? && ENV["DEMO_MODE"] != "1" ? "live" : "demo",
        afdc_key: ENV["AFDC_API_KEY"].present? ? "configured" : "DEMO_KEY (rate limited)",
        ai_available: Ai::StopAssistant.available?,
        vehicle: VehicleProfile.as_json,
        planner: { charge_window_pct: Planner::CHARGE_WINDOW_PCT, site_radius_m: Planner::SITE_RADIUS_M }
      }
    end
  end
end
