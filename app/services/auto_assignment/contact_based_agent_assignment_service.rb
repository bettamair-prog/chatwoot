class AutoAssignment::ContactBasedAgentAssignmentService
	# Assign a new conversation to the last agent who handled this contact
	# within the same account. We intentionally do not enforce inbox membership here,
	# because the goal is to keep the same agent-contact pair across inboxes.
	#
	# Usage:
	#   service = AutoAssignment::ContactBasedAgentAssignmentService.new(conversation: convo)
	#   service.perform  # sets convo.assignee if a suitable agent is found and marks the conversation
	pattr_initialize [:conversation!]

	def perform
		agent = last_assignee_for_contact
		unless agent
			Rails.logger.info("[ContactBasedAssignment] No previous assignee found for contact=#{conversation.contact_id} account=#{conversation.account_id} convo=#{conversation.id || 'new'}")
			return
		end

		# Do not persist here; let caller decide when to save (works with before_create hooks)
		Rails.logger.info("[ContactBasedAssignment] Assigning by contact mapping: contact=#{conversation.contact_id} -> agent=#{agent.id} (convo=#{conversation.id || 'new'}, inbox=#{conversation.inbox_id})")
		conversation.assignee = agent
		mark_assigned_by_contact_mapping
	end

	private

	def last_assignee_for_contact
		Conversation
			.where(account_id: conversation.account_id, contact_id: conversation.contact_id)
			.where.not(assignee_id: nil)
			.order(updated_at: :desc)
			.limit(1)
			.first&.assignee
	end

	def mark_assigned_by_contact_mapping
		conversation.additional_attributes ||= {}
		conversation.additional_attributes['assigned_by_contact_mapping'] = true
		conversation.additional_attributes['assigned_by'] = 'contact_mapping'
	end
end
