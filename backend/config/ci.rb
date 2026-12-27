# Run using bin/ci
CI.run do
  step "Setup", "bin/setup --skip-server"
  step "Style", "bin/rubocop"
  step "Tests", "bundle exec rspec"
  step "Security: gems", "bin/bundler-audit"
  step "Security: code", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
end
