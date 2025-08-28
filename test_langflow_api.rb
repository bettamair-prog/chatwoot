#!/usr/bin/env ruby

# Test script to check Langflow API connectivity
# Usage: rails runner test_langflow_api.rb

puts "🧪 Testing Langflow API Integration"
puts "=" * 50

# 1. Check if we have any Langflow hooks configured
hooks = Hook.where(app_id: 'langflow', status: 'enabled')
puts "📋 Found #{hooks.count} Langflow hooks"

if hooks.empty?
  puts "❌ No Langflow hooks found. Please configure Langflow integration first."
  exit 1
end

# 2. Find translation endpoint
translation_hook =
  hooks.find { |hook| hook.settings&.dig('endpoint_type') == 'translate_spanish_to_russian' } ||
  hooks.find { |hook| hook.settings&.dig('endpoint_type') == 'translate_russian_to_spanish' }

if translation_hook.nil?
  puts "❌ No translation endpoint found. Available hooks:"
  hooks.each do |hook|
    puts "   - #{hook.settings&.dig('endpoint_name')} (#{hook.settings&.dig('endpoint_type')})"
  end
  exit 1
end

puts "✅ Found translation hook: #{translation_hook.settings['endpoint_name']}"
puts "🔗 Endpoint URL: #{translation_hook.settings['endpoint_url']}"

# 3. Test API call with sample text
test_text = "Hello, how are you today?"
puts "\n🧪 Testing translation of: '#{test_text}'"

begin
  # Create a mock message for testing
  account = translation_hook.account
  message = OpenStruct.new(
    content: test_text,
    account: account,
    content_attributes: {}
  )
  
  # Call translation service
  service = LangflowTranslationService.new(
    message: message,
    target_language: 'ru'
  )
  
  result = service.call
  
  if result[:success]
    puts "✅ Translation successful!"
    puts "📝 Original: #{test_text}"
    puts "🔄 Translated: #{result[:translation]}"
  else
    puts "❌ Translation failed: #{result[:error]}"
  end
  
rescue => e
  puts "💥 Error occurred: #{e.message}"
  puts "🔍 Backtrace:"
  puts e.backtrace.first(5).join("\n")
end

puts "\n" + "=" * 50
puts "🏁 Test completed"
