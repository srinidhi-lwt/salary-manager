module Api
  # GET /api/me: who the app acts as, and who is named on what they record.
  class MeController < ApplicationController
    def show
      render json: current_user.as_json(only: %i[name role])
    end
  end
end
