module Api
  # GET /api/filter_options: the choices for the filters, read from the
  # tables so the screens never list countries or job titles themselves.
  class FilterOptionsController < ApplicationController
    def show
      render json: {
        countries: Country.order(:name).as_json(only: %i[code name currency]),
        departments: Department.includes(:job_titles).order(:name)
                               .as_json(only: %i[id name], include: { job_titles: { only: %i[id title level] } })
      }
    end
  end
end
