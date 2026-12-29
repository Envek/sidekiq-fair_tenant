# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.0] - 2026-12-29

### Changed

- `ActiveSupport::Duration` in `per` is now stored in job payload (`fair_tenant_queues`) in ISO 8601 format, e.g. `"PT1M"` instead of `"60"`. Already enqueued jobs are still processed correctly, but **this may break your code if it reads these values from job payload outside of the gem**.

### Fixed

- Loss of retried and scheduled jobs when `per` is an `ActiveSupport::Duration`, e.g. `per: 1.hour`. [#4](https://github.com/Envek/sidekiq-fair_tenant/issues/4)
- `NoMethodError` on enqueuing any job when ActiveSupport is not loaded (e.g. in standalone Sidekiq without Rails).

## [0.1.0] - 2024-01-12

- Initial release: multiple rules, configurable throttling window.
