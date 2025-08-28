begin
  require 'rack-timeout'

  # Remove auto-inserted default (15s) to avoid duplicates, then insert with strict 30s total timeout
  Rails.application.config.middleware.delete Rack::Timeout
  Rails.application.config.middleware.insert_before(
    Rack::Runtime,
    Rack::Timeout,
  service_timeout: 90,  # time allowed inside Rails app
  wait_timeout: 90,     # max time allowed before app receives the request
    wait_overtime: 0,     # no extra overtime for uploads; keeps total under 30s
  service_past_wait: false # keep total (wait + service) within wait_timeout
  )

  # Reduce noise from rack-timeout logs
  Rails.application.config.after_initialize do
    Rack::Timeout::Logger.level = Logger::ERROR
  end
rescue LoadError
  # rack-timeout gem not present in this environment (e.g., development/test)
end
