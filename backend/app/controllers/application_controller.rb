class ApplicationController < ActionController::API
  rescue_from ActiveRecord::RecordNotFound do |error|
    render json: { error: "No #{error.model.titleize.downcase} with id #{error.id}" }, status: :not_found
  end

  private

  # There is no sign-in yet, so the app acts as the first HR user. Changes
  # are already recorded against a real user, ready for when there is one.
  def current_user
    @current_user ||= User.order(:id).first or raise "No users: run bin/rails db:seed"
  end

  # A download that opens in Excel, named with today's date.
  def send_spreadsheet(name, headings, rows)
    send_data Spreadsheet.build(headings, rows), type: "text/csv; charset=utf-8", filename: "#{name}-#{Date.current.iso8601}.csv"
  end

  # Only plain values: anything else (an array, a hash) counts as missing.
  def text(key) = params[key].is_a?(String) ? params[key] : nil
end
