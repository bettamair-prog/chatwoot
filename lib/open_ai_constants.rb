# frozen_string_literal: true

module OpenAiConstants
  DEFAULT_MODEL = InstallationConfig.find_by(name: 'OPENAI_MODEL')&.value.presence || 'gpt-4o-mini'
  DEFAULT_ENDPOINT = 'https://api.openai.com'
end
