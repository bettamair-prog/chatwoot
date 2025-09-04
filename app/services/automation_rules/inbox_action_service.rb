class AutomationRules::InboxActionService
  def initialize(rule, account, inbox)
    @rule = rule
    @account = account
    @inbox = inbox
  end

  def perform
    Rails.logger.info "Executing inbox actions for rule #{@rule.id}, inbox #{@inbox.id}"
    @rule.actions.each do |action|
      action = action.with_indifferent_access
      Rails.logger.info "Executing action: #{action[:action_name]} with params: #{action[:action_params]}"
      begin
        send(action[:action_name], action[:action_params])
      rescue StandardError => e
        Rails.logger.error "Error executing inbox action #{action[:action_name]}: #{e.message}"
        ChatwootExceptionTracker.new(e, account: @account).capture_exception
      end
    end
  ensure
    Current.reset
  end

  private

  def assign_inbox_member(agent_ids = [])
    Rails.logger.info "Assigning inbox member: agent_ids = #{agent_ids}"
    return if agent_ids[0] == 'nil' || agent_ids.blank?

    return unless agent_belongs_to_account?(agent_ids)

    agent = @account.users.find_by(id: agent_ids[0])
    Rails.logger.info "Found agent: #{agent&.id}"
    return unless agent.present?

    # Add agent as member to the inbox
    if @inbox.members.include?(agent)
      Rails.logger.info "Agent #{agent.id} is already a member of inbox #{@inbox.id}"
    else
      Rails.logger.info "Adding agent #{agent.id} to inbox #{@inbox.id}"
      begin
        @inbox.inbox_members.create!(user: agent)
        Rails.logger.info "Successfully added agent #{agent.id} to inbox #{@inbox.id}"
      rescue ActiveRecord::RecordInvalid => e
        Rails.logger.error "Failed to add agent #{agent.id} to inbox #{@inbox.id}: #{e.message}"
      end
    end
  end

  def assign_agent(agent_ids = [])
    assign_inbox_member(agent_ids)
  end

  def agent_belongs_to_account?(agent_ids)
    @account.user_ids.include?(agent_ids[0])
  end
end
