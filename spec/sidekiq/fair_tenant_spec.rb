# frozen_string_literal: true

RSpec.describe Sidekiq::FairTenant do
  context "when throttling is not set up" do
    it "enqueues job to default job" do
      expect { SamplePlainJob.perform_async }.to enqueue_sidekiq_job.on("default")
    end
  end

  context "when throttling is set up" do
    subject(:enqueuer) { ->(**args) { SampleThrottledJob.set(**args).perform_async } }

    it "re-routes jobs above threshold for a single tenant" do
      # 1st job should be enqueued to the default queue
      expect { enqueuer.call(fair_tenant: :foo) }.to enqueue_sidekiq_job.on("whatever")

      # 2nd job should be enqueued to the slow queue as it exceeds threshold of 1
      expect { enqueuer.call(fair_tenant: :foo) }.to enqueue_sidekiq_job.on("whatever_supaslow")

      # However, 3rd job should be enqueued to the default queue as it is for a different tenant
      expect { enqueuer.call(fair_tenant: :bar) }.to enqueue_sidekiq_job.on("whatever")

      # And 4th job should be enqueued to the less slow queue as it super slow queue window has passed
      travel 1.hour + 1.second
      expect { enqueuer.call(fair_tenant: :foo) }.to enqueue_sidekiq_job.on("whatever_semislow")

      # After all time windows have passed, 5th job should be enqueued to the default queue
      travel 1.day + 1.second
      expect { enqueuer.call(fair_tenant: :foo) }.to enqueue_sidekiq_job.on("whatever")
    end
  end

  context "when job is pushed again after being serialized to JSON" do
    # Same as Sidekiq does for jobs from retry and scheduled sets
    def push_again(payload)
      Sidekiq::Client.push(Sidekiq.load_json(Sidekiq.dump_json(payload)))
    end

    let(:payload) do
      {
        "class" => "SampleThrottledJob", "queue" => "whatever", "args" => [], "fair_tenant" => "foo",
        "fair_tenant_queues" => [{ "queue" => "whatever_supaslow", "threshold" => 1, "per" => per }]
      }
    end

    it "stores durations in ISO 8601 format without changing options of the job class" do
      SampleThrottledJob.set(fair_tenant: :foo).perform_async

      rules = SampleThrottledJob.jobs.last["fair_tenant_queues"]
      expect(rules.map { |rule| rule["per"] || rule[:per] }).to eq(%w[P1D PT1H])

      rules = SampleThrottledJob.get_sidekiq_options["fair_tenant_queues"]
      expect(rules.map { |rule| rule[:per] }).to all(be_a(ActiveSupport::Duration))
    end

    it "stores durations for jobs that skip throttling at the first push" do
      SampleThrottledJob.set(queue: :another, fair_tenant: :foo).perform_async

      rules = SampleThrottledJob.jobs.last["fair_tenant_queues"]
      expect(rules.map { |rule| rule["per"] || rule[:per] }).to eq(%w[P1D PT1H])
    end

    it "re-routes scheduled job when its time comes" do
      SampleThrottledJob.set(fair_tenant: :foo).perform_in(10)
      scheduled = SampleThrottledJob.jobs.last.reject { |key, _| key == "at" }
      SampleThrottledJob.set(fair_tenant: :foo).perform_async
      Sidekiq::Queues.clear_all # matcher ignores jobs with already seen ids

      expect { push_again(scheduled) }.to enqueue_sidekiq_job.on("whatever_supaslow")
    end

    {
      "ISO 8601 duration" => "PT1H",
      "string with seconds from older versions" => "3600",
      "string with fractional seconds from older versions" => "3600.0",
      "number of seconds" => 3600
    }.each do |description, value|
      context "with time window as #{description}" do
        let(:per) { value }

        it "respects the time window" do
          expect { push_again(payload) }.to enqueue_sidekiq_job.on("whatever")
          expect { push_again(payload) }.to enqueue_sidekiq_job.on("whatever_supaslow")

          travel 1.hour + 1.second
          expect { push_again(payload) }.to enqueue_sidekiq_job.on("whatever")
        end
      end
    end
  end

  context "when another queue has been specified for a job at enqueue time" do
    subject(:enqueuer) { -> { SampleThrottledJob.set(queue: :another, fair_tenant: :foo).perform_async } }

    it "doesn't re-routes jobs" do
      # 1st job should be enqueued to the default queue
      expect { enqueuer.call }.to enqueue_sidekiq_job.on("another")

      # 2nd job should also be enqueued to the slow queue even if it exceeds threshold of 1
      expect { enqueuer.call }.to enqueue_sidekiq_job.on("another")
    end
  end

  context "using ActiveJob" do
    subject(:enqueuer) { ->(*args) { SampleActiveJob.perform_later(*args) } }

    it "re-routes jobs above threshold for a single tenant" do
      skip("ActiveJob supported only in Sidekiq 6+") if Gem::Version.new(Sidekiq::VERSION) < Gem::Version.new("6.0.1")

      # 1st job should be enqueued to the default queue
      expect { enqueuer.call }.to enqueue_sidekiq_job.on("whatever")

      # 2nd job should be enqueued to the slow queue as it exceeds threshold of 1
      expect { enqueuer.call }.to enqueue_sidekiq_job.on("whatever_supaslow")

      # However, 3rd job should be enqueued to the default queue as it is for a different tenant
      expect { enqueuer.call("bar") }.to enqueue_sidekiq_job.on("whatever")

      # And 4th job should be enqueued to the less slow queue as it super slow queue window has passed
      travel 1.hour + 1.second
      expect { enqueuer.call }.to enqueue_sidekiq_job.on("whatever_semislow")

      # After all time windows have passed, 5th job should be enqueued to the default queue
      travel 1.day + 1.second
      expect { enqueuer.call }.to enqueue_sidekiq_job.on("whatever")
    end
  end

  context "when another queue has been specified for an ActiveJob at enqueue time" do
    subject(:enqueuer) { -> { SampleActiveJob.set(queue: :another).perform_later } }

    it "doesn't re-routes jobs" do
      skip("ActiveJob supported only in Sidekiq 6+") if Gem::Version.new(Sidekiq::VERSION) < Gem::Version.new("6.0.1")

      # 1st job should be enqueued to the default queue
      expect { enqueuer.call }.to enqueue_sidekiq_job.on("another")

      # 2nd job should also be enqueued to the set up queue even if it exceeds threshold of 1
      expect { enqueuer.call }.to enqueue_sidekiq_job.on("another")
    end
  end

  context "without ActiveSupport" do
    it "re-routes jobs above threshold" do
      output, status = Open3.capture2e(RbConfig.ruby, "-Ilib", "spec/support/standalone.rb")

      expect(status).to be_success, output
      expect(output).to include('[["default", 2], ["slow", 1]]')
    end
  end
end
