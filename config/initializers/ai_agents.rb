# frozen_string_literal: true

# AI Agents configuration
# Note: 'agents' gem should be added to Gemfile if needed

begin
  require 'agents'

  Rails.application.config.after_initialize do
    # Check if database and table exist before trying to access InstallationConfig
    begin
      next unless ActiveRecord::Base.connection.table_exists?('installation_configs')
    rescue ActiveRecord::NoDatabaseError, PG::ConnectionBad => e
      Rails.logger.warn "Database not available during AI Agents initialization: #{e.message}"
      next
    end
    
    api_key = InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_API_KEY')&.value
    model = InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_MODEL')&.value.presence || 'gpt-3.5-turbo'
    api_endpoint = InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_ENDPOINT')&.value || 'https://api.openai.com'

    if api_key.present?
      Agents.configure do |config|
        config.openai_api_key = api_key
        if api_endpoint.present?
          api_base = "#{api_endpoint.chomp('/')}/v1"
          config.openai_api_base = api_base
        end
        config.default_model = model
        config.debug = false
      end
    end
  end
rescue LoadError => e
  Rails.logger.warn "Agents gem not available: #{e.message}. Skipping AI Agents configuration."
rescue StandardError => e
  Rails.logger.error "Failed to configure AI Agents SDK: #{e.message}"
end
