module Api
  # POST /api/employees/:employee_id/salary_changes records a pay change.
  class SalaryChangesController < ApplicationController
    def create
      employee = Employee.find(params[:employee_id])
      change = SalaryChange.new(
        employee:, recorded_by: current_user,
        reason: text(:reason), note: text(:note), added_on:, annual_salary: amount(:annual_salary),
        rsu_amount: amount(:rsu_amount), variable_pay_amount: amount(:variable_pay_amount),
        job_title: JobTitle.find_by(id: params[:job_title_id].to_s.presence)
      )

      if change.save
        render json: { employee: EmployeeSerializer.new(employee.reload).as_json }, status: :created
      else
        render json: { errors: change.errors.full_messages, field_errors: change.errors.to_hash(true) },
               status: :unprocessable_content
      end
    end

    private

    # Nonsense counts as missing, and the rules then say so.
    def amount(key) = BigDecimal(params[key].to_s, exception: false)&.then { |it| it if it.finite? }

    def added_on
      Date.iso8601(text(:added_on).to_s)
    rescue Date::Error
      nil
    end
  end
end
