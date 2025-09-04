class Integrations::Openai::ProcessorService < Integrations::OpenaiBaseService
  AGENT_INSTRUCTION = 'You are a helpful support agent.'.freeze
  LANGUAGE_INSTRUCTION = 'Ensure that the reply should be in user language.'.freeze
  def reply_suggestion_message
    make_api_call(reply_suggestion_body)
  end

  def summarize_message
    make_api_call(summarize_body)
  end

  def rephrase_message
    make_api_call(build_api_call_body("#{AGENT_INSTRUCTION} Please rephrase the following response. " \
                                      "#{LANGUAGE_INSTRUCTION}"))
  end

  def fix_spelling_grammar_message
    make_api_call(build_api_call_body("#{AGENT_INSTRUCTION} Please fix the spelling and grammar of the following response. " \
                                      "#{LANGUAGE_INSTRUCTION}"))
  end

  def shorten_message
    make_api_call(build_api_call_body("#{AGENT_INSTRUCTION} Please shorten the following response. " \
                                      "#{LANGUAGE_INSTRUCTION}"))
  end

  def expand_message
    make_api_call(build_api_call_body("#{AGENT_INSTRUCTION} Please expand the following response. " \
                                      "#{LANGUAGE_INSTRUCTION}"))
  end

  def make_friendly_message
    make_api_call(build_api_call_body("#{AGENT_INSTRUCTION} Please make the following response more friendly. " \
                                      "#{LANGUAGE_INSTRUCTION}"))
  end

  def make_formal_message
    make_api_call(build_api_call_body("#{AGENT_INSTRUCTION} Please make the following response more formal. " \
                                      "#{LANGUAGE_INSTRUCTION}"))
  end

  def simplify_message
    make_api_call(build_api_call_body("#{AGENT_INSTRUCTION} Please simplify the following response. " \
                                      "#{LANGUAGE_INSTRUCTION}"))
  end

  def ai_direct_message
    contact_attributes = format_contact_attributes
    instruction = event.dig('data', 'content').to_s

    system_prompt = prompt_from_file('ai_direct', enterprise: false)
    # Inject both contact attributes and the controller-provided instruction as {{developer_instruction}}
    system_prompt = inject_contact_attributes(
      system_prompt,
      contact_attributes.merge(developer_instruction: instruction)
    )

    body = {
      model: selected_model,
      messages: [
        { role: 'system', content: system_prompt }
      ].concat(conversation_messages(in_array_format: true))
    }.to_json

    make_api_call(body)
  end

  def reply_suggestion_body
    contact_attributes = format_contact_attributes
    system_prompt = prompt_from_file('reply', enterprise: false)
    system_prompt = inject_contact_attributes(system_prompt, contact_attributes)
    
    {
      model: selected_model,
      messages: [
        { role: 'system',
          content: system_prompt }
      ].concat(conversation_messages(in_array_format: true))
    }.to_json
  end

  def summarize_body
    contact_attributes = format_contact_attributes
    system_prompt = prompt_from_file('summary', enterprise: false)
    system_prompt = inject_contact_attributes(system_prompt, contact_attributes)
    
    {
      model: selected_model,
      messages: [
        { role: 'system',
          content: system_prompt }
      ].concat(conversation_messages(in_array_format: true))
    }.to_json
  end

  private

  def prompt_from_file(file_name, enterprise: false)
    # First check if custom prompts exist in hook settings
    if @hook&.settings&.dig('prompts', file_name).present?
      return @hook.settings['prompts'][file_name]
    end

    # Fall back to file-based prompts
    path = enterprise ? 'enterprise/lib/enterprise/integrations/openai_prompts' : 'lib/integrations/openai/openai_prompts'
    Rails.root.join(path, "#{file_name}.txt").read
  end

  def build_api_call_body(system_content, user_content = event['data']['content'])
    {
      model: selected_model,
      messages: [
        { role: 'system', content: system_content },
        { role: 'user', content: user_content }
      ]
    }.to_json
  end

  def conversation_messages(in_array_format: false)
    messages = init_messages_body(in_array_format)

    if contact_has_multiple_conversations?
      add_messages_until_token_limit_from_merged(conversation, messages, in_array_format)
    else
      add_messages_until_token_limit(conversation, messages, in_array_format)
    end
  end

  def add_messages_until_token_limit_from_merged(conversation, messages, in_array_format, start_from = 0)
    character_count = start_from
    conversation.merged_messages_chronological.where(message_type: [:incoming, :outgoing]).where(private: false).reorder('messages.id desc').each do |message|
      character_count, message_added = add_message_if_within_limit(character_count, message, messages, in_array_format)
      break unless message_added
    end
    messages
  end

  def add_message_if_within_limit(character_count, message, messages, in_array_format)
    if valid_message?(message, character_count)
      add_message_to_list(message, messages, in_array_format)
      character_count += message.content.length
      [character_count, true]
    else
      [character_count, false]
    end
  end

  def valid_message?(message, character_count)
    message.content.present? && character_count + message.content.length <= TOKEN_LIMIT
  end

  def add_message_to_list(message, messages, in_array_format)
    formatted_message = format_message(message, in_array_format)
    messages.prepend(formatted_message)
  end

  def init_messages_body(in_array_format)
    in_array_format ? [] : ''
  end

  def format_message(message, in_array_format)
    in_array_format ? format_message_in_array(message) : format_message_in_string(message)
  end

  def format_message_in_array(message)
    role = message.incoming? ? 'user' : 'assistant'
    { role: role, content: message.content }
  end

  def contact_has_multiple_inboxes?
    return false unless conversation&.contact_id && conversation&.account_id
    contact = conversation.contact
    return false unless contact
    # Count only contact_inboxes that belong to the same account (through inbox.account_id)
    inbox_ids = contact.contact_inboxes.joins(:inbox).where(inboxes: { account_id: conversation.account_id }).pluck(:inbox_id).uniq
    inbox_ids.length > 1
  end

  def contact_has_multiple_conversations?
    return false unless conversation&.contact_id && conversation&.account_id
    contact = conversation.contact
    return false unless contact
    # Count conversations for this contact in the same account
    Conversation.where(contact_id: contact.id, account_id: conversation.account_id).count > 1
  end

  def summarize_body
    contact_attributes = format_contact_attributes
    system_prompt = prompt_from_file('summary', enterprise: false)
    system_prompt = inject_contact_attributes(system_prompt, contact_attributes)
    
    {
      model: selected_model,
      messages: [
        { role: 'system',
          content: system_prompt }
      ].concat(conversation_messages(in_array_format: true))
    }.to_json
  end

  def format_contact_attributes
    return {} unless conversation&.contact&.custom_attributes.present?
    
    attributes = conversation.contact.custom_attributes
    {
      buyer_name: attributes['buyer_name'],
      buyer_email: attributes['buyer_email'], 
      buyer_city: attributes['buyer_city'],
      buyer_country_code: attributes['buyer_country_code'],
      buyer_lat: attributes['buyer_lat'],
      buyer_lng: attributes['buyer_lng'],
      buyer_zip: attributes['buyer_zip'],
      buyer_profile_url: attributes['buyer_profile_url'],
      buyer_approximated_location: attributes['buyer_approximated_location'],
      buyer_approx_radius: attributes['buyer_approx_radius'],
      seller_type: attributes['seller_type'],
      item_title: attributes['item_title'],
      item_description: attributes['item_description'],
      item_price_value: attributes['item_price_value'],
      item_price_currency: attributes['item_price_currency'],
      item_condition: attributes['item_condition'],
      item_url: attributes['item_url'],
      item_published_at: attributes['item_published_at'],
      city: attributes['city'],
      country_code: attributes['country_code'],
      lat: attributes['lat'],
      lng: attributes['lng'],
      zip: attributes['zip'],
      approximated_location: attributes['approximated_location'],
      approx_radius: attributes['approx_radius'],
      username: attributes['username'],
      profile_url: attributes['profile_url'],
      rating: attributes['rating'],
      gender: attributes['gender'],
      last_seen: attributes['last_seen'],
      source: attributes['source'],
      wallapop_id: attributes['wallapop_id'],
      web_slug: attributes['web_slug'],
      chat_hash: attributes['chat_hash'],
      item_bump_type: attributes['item_bump_type'],
      item_views: attributes['item_views'],
      micro_name: attributes['micro_name'],
      waha_whatsapp_chat_id: attributes['waha_whatsapp_chat_id'],
      waha_whatsapp_jid: attributes['waha_whatsapp_jid'],
      waha_whatsapp_lid: attributes['waha_whatsapp_lid']
    }.compact
  end

  def inject_contact_attributes(prompt, attributes)
    return prompt if attributes.empty?

    # Process Handlebars-style conditional blocks {{#variable}}...{{/variable}}
    attributes.each do |key, value|
      if value.present?
        # Replace conditional blocks - keep content if variable exists
        block_pattern = /\{\{##{key}\}\}(.*?)\{\{\/#{key}\}\}/m
        prompt = prompt.gsub(block_pattern, '\1')
      else
        # Remove conditional blocks if variable doesn't exist
        block_pattern = /\{\{##{key}\}\}.*?\{\{\/#{key}\}\}/m
        prompt = prompt.gsub(block_pattern, '')
      end

      # Replace simple variables
      placeholder = "{{#{key}}}"
      prompt = prompt.gsub(placeholder, value.to_s) if value.present?
    end

    # Remove any remaining conditional blocks for variables not in attributes
    prompt = prompt.gsub(/\{\{#\w+\}\}.*?\{\{\/\w+\}\}/m, '')

    prompt
  end
end

# Integrations::Openai::ProcessorService.prepend_mod_with('Integrations::OpenaiProcessorService')
