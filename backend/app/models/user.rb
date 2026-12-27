# Someone in the HR team who records pay changes; role is their job there.
# Kept even after they leave, so the audit trail always names a real person.
class User < ApplicationRecord
  normalizes :email, with: ->(value) { value.strip.downcase }
  normalizes :name, :role, with: ->(value) { value.squish }

  validates :name, :role, presence: true
  validates :email, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
end
