# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Loss of retried and scheduled jobs when `per` is an `ActiveSupport::Duration`. [#4](https://github.com/Envek/sidekiq-fair_tenant/issues/4)

  Durations are now stored in job payload in ISO 8601 format. Already enqueued jobs with number of seconds stored as a string are handled too.

- `NoMethodError` on enqueuing any job when ActiveSupport is not loaded (e.g. in standalone Sidekiq without Rails).

## [0.1.0] - 2024-01-12

- Initial release: multiple rules, configurable throttling window.
