# frozen_string_literal: true

# Usage via Rails runner:
#   rails runner 'Scripts::TestLangflowWorkers.run'
# or simply load the file directly:
#   rails runner lib/scripts/test_langflow_workers.rb
#
# This is a safe, side-effect-free harness. It only reads InstallationConfig
# to print/show the configured Langflow max concurrency.

module Scripts
  class TestLangflowWorkers
    def self.run
      value = InstallationConfig.find_by(name: 'LANGFLOW_MAX_CONCURRENT_REQUESTS')&.value
      value = value.presence || 'not set'
      message = "Langflow max concurrent requests: #{value}"
      puts message
      Rails.logger.info(message) if defined?(Rails)
      value
    end
  end
end
