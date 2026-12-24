# frozen_string_literal: true

# Minimal application, required by anyway_config to load configuration when Rails is present
class TestApp < Rails::Application
  config.root = File.expand_path("..", __dir__)
  config.eager_load = false
  config.logger = Logger.new(nil)
end
