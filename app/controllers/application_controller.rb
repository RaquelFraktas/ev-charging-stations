class ApplicationController < ActionController::API
  rescue_from HttpJson::Error do |e|
    # 422: something the user typed (e.g. a place we couldn't find). Otherwise an upstream failure.
    render json: { error: e.message }, status: e.status == 422 ? :unprocessable_entity : :bad_gateway
  end

  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Trip not found. Start a new plan." }, status: :not_found
  end
end
