require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_record/railtie"
require "action_controller/railtie"

Bundler.require(*Rails.groups)

module Backend
  class Application < Rails::Application
    config.load_defaults 8.1
    config.autoload_lib(ignore: %w[assets tasks])

    # "Today" is India's date: a raise dated 1 Apr starts at midnight IST.
    # Times are still stored in UTC.
    config.time_zone = "Asia/Kolkata"

    # SQL, not schema.rb: it keeps database triggers and views.
    config.active_record.schema_format = :sql

    config.api_only = true

    # The built React app, which Rails serves in production.
    config.x.frontend_index = Rails.root.join("../frontend/dist/index.html")
  end
end
