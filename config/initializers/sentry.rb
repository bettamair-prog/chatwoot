begin
  telemetry_disabled = ENV['DISABLE_TELEMETRY'] == 'true'
  raw_dsn = ENV['SENTRY_DSN']
  # Strip surrounding quotes and whitespace if the DSN was provided as "" or ''
  sanitized_dsn = raw_dsn.to_s.strip.sub(/\A["']/, '').sub(/["']\z/, '')

  if !telemetry_disabled && sanitized_dsn.present?
    Sentry.init do |config|
      config.dsn = sanitized_dsn
      config.enabled_environments = %w[staging production]

      # To activate performance monitoring, set one of these options.
      # We recommend adjusting the value in production:
      config.traces_sample_rate = 0.1 if ENV['ENABLE_SENTRY_TRANSACTIONS']

      config.excluded_exceptions += ['Rack::Timeout::RequestTimeoutException']

      # to track post data in sentry
      config.send_default_pii = true unless ENV['DISABLE_SENTRY_PII']
    end
  end
rescue StandardError => e
  # Never crash app boot due to Sentry misconfiguration
  Rails.logger.warn("Sentry initialization skipped: #{e.class} #{e.message}") if defined?(Rails)
end
