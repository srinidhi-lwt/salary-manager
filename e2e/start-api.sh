#!/bin/sh
# Makes the browser tests' own database from the app's structure, then starts
# the API on it. The name is fixed here and checked again in server.ru.
set -e
cd "$(dirname "$0")/../backend"
export RAILS_ENV=test DATABASE_URL="${E2E_POSTGRES:-postgres://localhost}/salary_manager_e2e"
bin/rails db:create db:test:load_schema
exec bundle exec puma -b "tcp://127.0.0.1:${API_PORT}" ../e2e/server.ru
