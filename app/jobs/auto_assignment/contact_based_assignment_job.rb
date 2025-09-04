class AutoAssignment::ContactBasedAssignmentJob < ApplicationJob
  queue_as :low

  def perform(conversation_id)
    conversation = Conversation.find_by(id: conversation_id)
    return if conversation.blank?
    return unless conversation.assignee_id.blank?

    Rails.logger.info("[ContactBasedAssignmentJob] Trying assignment for convo=#{conversation.id} contact=#{conversation.contact_id}")
    AutoAssignment::ContactBasedAgentAssignmentService.new(conversation: conversation).perform

    if conversation.assignee_id.present?
      conversation.save!
      Rails.logger.info("[ContactBasedAssignmentJob] Assigned convo=#{conversation.id} to agent=#{conversation.assignee_id}")
    else
      Rails.logger.info("[ContactBasedAssignmentJob] No agent found for convo=#{conversation.id}")
    end
  end
end
