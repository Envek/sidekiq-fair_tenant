# frozen_string_literal: true

# Executed in a separate process by specs to check that the gem works without ActiveSupport

# It is in the bundle for ActiveJob specs, and anyway_config loads parts of it when it is available
$LOAD_PATH.reject! { |path| path.match?(%r{/activesupport\b}) }

require "sidekiq"
require "sidekiq/testing"
require "sidekiq/fair_tenant"

class PlainJob
  include Sidekiq::Worker
end

module Nested
  class ThrottledJob
    include Sidekiq::Worker

    sidekiq_options queue: "default", fair_tenant_queues: [{ queue: "slow", threshold: 1, per: 60 }]

    def self.fair_tenant(*)
      "standalone"
    end
  end
end

PlainJob.perform_async
Nested::ThrottledJob.perform_async
# Retried and scheduled jobs are pushed with class name instead of class and with all options parsed from JSON
Sidekiq::Client.push(
  "class" => "Nested::ThrottledJob", "args" => [], "queue" => "default",
  "fair_tenant_queues" => [{ "queue" => "slow", "threshold" => 1, "per" => 60 }]
)

abort "ActiveSupport must not be loaded" if defined?(ActiveSupport)

puts Sidekiq::Queues.jobs_by_queue.transform_values(&:size).sort.inspect
