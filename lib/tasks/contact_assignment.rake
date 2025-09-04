namespace :assignment do
  desc 'Assign a specific conversation by contact mapping: rake assignment:conversation_by_contact_mapping[conversation_id]'
  task :conversation_by_contact_mapping, [:conversation_id] => :environment do |_t, args|
    raise 'conversation_id is required' if args[:conversation_id].blank?

    convo = Conversation.find_by(id: args[:conversation_id])
    if convo.nil?
      puts "Conversation #{args[:conversation_id]} not found"
      next
    end

    before = convo.assignee_id
    AutoAssignment::ContactBasedAgentAssignmentService.new(conversation: convo).perform
    if convo.assignee_id.present? && convo.assignee_id != before
      convo.save!
      puts "Assigned conversation #{convo.id} to user #{convo.assignee_id} via contact mapping"
    else
      puts "No suitable agent found for conversation #{convo.id}; remains unassigned"
    end
  end

  desc 'Assign all unassigned conversations for a contact in an account: rake assignment:contact_unassigned_by_contact_mapping[contact_id,account_id]'
  task :contact_unassigned_by_contact_mapping, [:contact_id, :account_id] => :environment do |_t, args|
    raise 'contact_id is required' if args[:contact_id].blank?
    raise 'account_id is required' if args[:account_id].blank?

    contact_id = args[:contact_id].to_i
    account_id = args[:account_id].to_i

    scope = Conversation.where(account_id: account_id, contact_id: contact_id, assignee_id: nil)
    total = scope.count
    updated = 0
    puts "Processing #{total} unassigned conversation(s) for contact=#{contact_id} account=#{account_id}"

    scope.find_each do |convo|
      before = convo.assignee_id
      AutoAssignment::ContactBasedAgentAssignmentService.new(conversation: convo).perform
      if convo.assignee_id.present? && convo.assignee_id != before
        convo.save!
        updated += 1
        puts "  ✔ Assigned conversation #{convo.id} to user #{convo.assignee_id}"
      else
        puts "  • Skipped conversation #{convo.id} (no previous agent found)"
      end
    end

    puts "Done. Updated #{updated}/#{total} conversations."
  end
end
