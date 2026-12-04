module Api
  # Place suggestions for the Start/Destination boxes. Proxies OpenRouteService
  # autocomplete so the API key stays on the server.
  class PlacesController < ApplicationController
    MIN_CHARS = 3

    # GET /api/places?q=orla[&lat=..&lng=..]  ->  { places: [{ label:, lat:, lng: }] }
    def index
      q = params[:q].to_s.strip
      return render(json: { places: [] }) if q.length < MIN_CHARS || !Routing::OrsClient.configured?

      near = { lat: params[:lat].to_f, lng: params[:lng].to_f } if params[:lat].present? && params[:lng].present?
      render json: { places: Routing::OrsClient.new.autocomplete(q, near: near) }
    end
  end
end
