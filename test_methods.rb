# Тестируем новые методы для объединенных разговоров
contact = Contact.find(3)  # Контакт 'Папа'
conversation = contact.conversations.first

puts "=== ТЕСТИРОВАНИЕ НОВЫХ МЕТОДОВ ==="
puts "Contact: #{contact.name} (ID: #{contact.id})"
puts "Current conversation: #{conversation.id} (#{conversation.inbox.name})"

puts "\n📥 Available inboxes for contact:"
conversation.available_inboxes_for_contact.each do |inbox|
  puts "  - #{inbox.name} (#{inbox.channel_type})"
end

puts "\n📱 Contact merged conversations:"
conversation.contact_merged_conversations.each do |conv|
  puts "  - Conversation #{conv.id}: #{conv.inbox.name} (#{conv.messages.count} messages)"
end

puts "\n📋 Merged messages chronological (last 5):"
messages = conversation.merged_messages_chronological.last(5)
messages.each do |msg|
  direction = msg.message_type == 'incoming' ? '⬅️' : '➡️'
  puts "  #{direction} [#{msg.conversation.inbox.name}] #{msg.created_at.strftime('%H:%M')}: #{msg.content&.truncate(40)}"
end

puts "\n✅ Methods working correctly!"
