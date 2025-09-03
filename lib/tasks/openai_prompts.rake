# frozen_string_literal: true

# Rake tasks to inspect and manage OpenAI integration prompts stored in DB.
# Usage examples (inside the Rails container):
#   bundle exec rake openai:prompts
#   bundle exec rake "openai:set_prompts[<HOOK_ID>,<AI_DIRECT>,<REPLY>,<SUMMARY>]"

namespace :openai do
  desc "Print OpenAI hook prompts for all accounts/inboxes"
  task prompts: :environment do
    hooks = Integrations::Hook.where(app_id: 'openai')
    if hooks.none?
      puts 'No OpenAI hooks found'
      next
    end

    hooks.find_each do |h|
      prompts = h.settings.is_a?(Hash) ? h.settings['prompts'] : nil
      puts "\nHook #{h.id} account_id=#{h.account_id} inbox_id=#{h.inbox_id} enabled=#{h.enabled} status=#{h.status}"
      puts "  settings: #{h.settings.inspect}"
      
      if prompts.present?
        all_prompt_types = %w[ai_direct reply summary rephrase fix_spelling_grammar shorten expand make_friendly make_formal simplify]
        all_prompt_types.each do |prompt_type|
          value = prompts[prompt_type]&.truncate(80)
          puts "  prompts.#{prompt_type}: #{value.inspect}"
        end
      else
        puts '  prompts: nil'
      end
    end
  end

  desc "Update OpenAI hook prompts. Usage: rake \"openai:set_prompts[HOOK_ID,AI_DIRECT,REPLY,SUMMARY]\""
  task :set_prompts, %i[hook_id ai_direct reply summary] => :environment do |_t, args|
    unless args[:hook_id]
      abort 'Usage: rake "openai:set_prompts[HOOK_ID,AI_DIRECT,REPLY,SUMMARY]"'
    end

    hook = Integrations::Hook.find(args[:hook_id])
    settings = (hook.settings || {}).deep_dup
    settings['prompts'] ||= {}
    settings['prompts']['ai_direct'] = args[:ai_direct] if args.key?(:ai_direct)
    settings['prompts']['reply']     = args[:reply] if args.key?(:reply)
    settings['prompts']['summary']   = args[:summary] if args.key?(:summary)

    hook.update!(settings: settings, enabled: true, status: 'enabled')
    puts "Updated prompts for hook #{hook.id}"
  end

  desc "Test AI Direct functionality"
  task :test_ai_direct, [:hook_id] => :environment do |_t, args|
    unless args[:hook_id]
      abort 'Usage: rake "openai:test_ai_direct[HOOK_ID]"'
    end

    hook = Integrations::Hook.find(args[:hook_id])
    
    puts "Testing AI Direct for hook #{hook.id}"
    puts "Hook settings: #{hook.settings.inspect}"
    
    # Create a mock event
    event = { 'name' => 'ai_direct', 'data' => { 'content' => 'Test message' } }
    
    # Create mock conversation
    conversation = double('conversation')
    allow(conversation).to receive(:contact).and_return(double('contact', custom_attributes: {}))
    allow(conversation).to receive(:messages).and_return([])
    
    # Create service instance
    service = Integrations::Openai::ProcessorService.new(hook: hook, event: event)
    service.instance_variable_set(:@conversation, conversation)
    
    # Test prompt_from_file
    puts "\nTesting prompt_from_file:"
    puts "ai_direct prompt: #{service.send(:prompt_from_file, 'ai_direct').inspect}"
    puts "reply prompt: #{service.send(:prompt_from_file, 'reply').inspect}"
    
    # Test ALLOWED_EVENT_NAMES
    puts "\nALLOWED_EVENT_NAMES include ai_direct: #{service.class::ALLOWED_EVENT_NAMES.include?('ai_direct')}"
  end

  desc "Set default prompts for all 10 prompt types"
  task :set_default_prompts, [:hook_id] => :environment do |_t, args|
    unless args[:hook_id]
      abort 'Usage: rake "openai:set_default_prompts[HOOK_ID]"'
    end

    hook = Integrations::Hook.find(args[:hook_id])
    settings = (hook.settings || {}).deep_dup
    settings['prompts'] ||= {}

    default_prompts = {
      'ai_direct' => 'You are a helpful AI assistant. Provide direct responses to user queries.',
      'reply' => 'Please suggest a reply to the following customer message. Keep your reply helpful and not too long.',
      'summary' => 'Please summarize the key points from the following conversation between support agents and customer as bullet points.',
      'rephrase' => 'Please rephrase the following response.',
      'fix_spelling_grammar' => 'Please fix the spelling and grammar of the following response.',
      'shorten' => 'Please shorten the following response.',
      'expand' => 'Please expand the following response.',
      'make_friendly' => 'Please make the following response more friendly.',
      'make_formal' => 'Please make the following response more formal.',
      'simplify' => 'Please simplify the following response.'
    }

    settings['prompts'].merge!(default_prompts)
    hook.update!(settings: settings, enabled: true, status: 'enabled')
    
    puts "Set default prompts for hook #{hook.id}"
    puts "Prompts: #{settings['prompts'].keys.join(', ')}"
  end
end
