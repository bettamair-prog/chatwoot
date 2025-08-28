class ConversationFinder
  attr_reader :current_user, :current_account, :params

  DEFAULT_STATUS = 'open'.freeze
  SORT_OPTIONS = {
    'last_activity_at_asc' => %w[sort_on_last_activity_at asc],
    'last_activity_at_desc' => %w[sort_on_last_activity_at desc],
    'created_at_asc' => %w[sort_on_created_at asc],
    'created_at_desc' => %w[sort_on_created_at desc],
    'priority_asc' => %w[sort_on_priority asc],
    'priority_desc' => %w[sort_on_priority desc],
    'waiting_since_asc' => %w[sort_on_waiting_since asc],
    'waiting_since_desc' => %w[sort_on_waiting_since desc],

    # To be removed in v3.5.0
    'latest' => %w[sort_on_last_activity_at desc],
    'sort_on_created_at' => %w[sort_on_created_at asc],
    'sort_on_priority' => %w[sort_on_priority desc],
    'sort_on_waiting_since' => %w[sort_on_waiting_since asc]
  }.with_indifferent_access
  # assumptions
  # inbox_id if not given, take from all conversations, else specific to inbox
  # assignee_type if not given, take 'all'
  # conversation_status if not given, take 'open'

  # response of this class will be of type
  # {conversations: [array of conversations], count: {open: count, resolved: count}}

  # params
  # assignee_type, inbox_id, :status

  def initialize(current_user, params)
    @current_user = current_user
    @current_account = current_user.account
    @is_admin = current_account.account_users.find_by(user_id: current_user.id)&.administrator?
    @params = params
  end

  def perform
    Rails.logger.info "[ConversationFinder] Starting perform with params: #{params.inspect}"
    
    set_up

  # If the view is filtered by a specific inbox, expand the set to include
  # other conversations of the same contacts (within permitted inboxes), so
  # the merge step can build a single merged thread per contact.
  expand_with_contact_conversations_if_inbox_filtered

    mine_count, unassigned_count, all_count, = set_count_for_all_conversations
    assigned_count = all_count - unassigned_count

    filter_by_assignee_type

    Rails.logger.info "[ConversationFinder] Before merge: #{conversations.count} conversations"
    Rails.logger.info "[ConversationFinder] Conversations IDs: #{conversations.pluck(:id, :contact_id)}"

    # Применяем объединение разговоров по контактам, если не передан параметр disable_merge
    final_conversations = conversations
    if params[:disable_conversation_merge] != 'true'
      Rails.logger.info "[ConversationFinder] Applying conversation merge"
      final_conversations = ConversationMergeService.new(final_conversations, current_account).perform
      Rails.logger.info "[ConversationFinder] After merge: #{final_conversations.count} conversations"
  # Normalize inbox_id for merged conversations within inbox-scoped views
  normalize_merged_conversations_inbox!(final_conversations)
    else
      Rails.logger.info "[ConversationFinder] Skipping conversation merge (disabled)"
  # Even when merge is disabled, annotate conversations with merged hints to keep UI consistent
  final_conversations = annotate_merged_hints(final_conversations)
    end

    {
      conversations: final_conversations,
      count: {
        mine_count: mine_count,
        assigned_count: assigned_count,
        unassigned_count: unassigned_count,
        all_count: all_count
      }
    }
  end

  private

  def set_up
    set_inboxes
    set_team
    set_assignee_type

    find_all_conversations
    filter_by_status unless params[:q]
    filter_by_team
    filter_by_labels
    filter_by_query
    filter_by_source_id
  end

  def set_inboxes
    @inbox_ids = if params[:inbox_id]
                   @current_user.assigned_inboxes.where(id: params[:inbox_id])
                 else
                   @current_user.assigned_inboxes.pluck(:id)
                 end
  end

  def set_assignee_type
    @assignee_type = params[:assignee_type]
  end

  def set_team
    @team = current_account.teams.find(params[:team_id]) if params[:team_id]
  end

  def find_conversation_by_inbox
    @conversations = current_account.conversations

    return unless params[:inbox_id]

    @conversations = @conversations.where(inbox_id: @inbox_ids)
  end

  def find_all_conversations
    find_conversation_by_inbox
    # Apply permission-based filtering
    @conversations = Conversations::PermissionFilterService.new(
      @conversations,
      current_user,
      current_account
    ).perform
    filter_by_conversation_type if params[:conversation_type]
    @conversations
  end

  # When an inbox filter is applied, include all conversations for the same
  # contacts across permitted inboxes to enable merged view in any inbox tab.
  def expand_with_contact_conversations_if_inbox_filtered
    return unless params[:inbox_id].present?
    return if @conversations.blank?

    begin
      contact_ids = @conversations.pluck(:contact_id).uniq
      permitted_inbox_ids = @current_user.assigned_inboxes.pluck(:id)
      extra_ids = current_account.conversations.where(
        contact_id: contact_ids,
        inbox_id: permitted_inbox_ids
      ).pluck(:id)

      combined_ids = (@conversations.pluck(:id) + extra_ids).uniq
      @conversations = current_account.conversations.where(id: combined_ids)

      # Re-apply permission filter to be safe
      @conversations = Conversations::PermissionFilterService.new(
        @conversations,
        current_user,
        current_account
      ).perform
    rescue StandardError => e
      Rails.logger.warn "[ConversationFinder] expand_with_contact_conversations_if_inbox_filtered failed: #{e.message}"
    end
  end

  def filter_by_assignee_type
    case @assignee_type
    when 'me'
      @conversations = @conversations.assigned_to(current_user)
    when 'unassigned'
      @conversations = @conversations.unassigned
    when 'assigned'
      @conversations = @conversations.assigned
    end
    @conversations
  end

  def filter_by_conversation_type
    case @params[:conversation_type]
    when 'mention'
      conversation_ids = current_account.mentions.where(user: current_user).pluck(:conversation_id)
      @conversations = @conversations.where(id: conversation_ids)
    when 'participating'
      @conversations = current_user.participating_conversations.where(account_id: current_account.id)
    when 'unattended'
      @conversations = @conversations.unattended
    end
    @conversations
  end

  def filter_by_query
    return unless params[:q]

    allowed_message_types = [Message.message_types[:incoming], Message.message_types[:outgoing]]
    @conversations = conversations.joins(:messages).where('messages.content ILIKE :search', search: "%#{params[:q]}%")
                                  .where(messages: { message_type: allowed_message_types }).includes(:messages)
                                  .where('messages.content ILIKE :search', search: "%#{params[:q]}%")
                                  .where(messages: { message_type: allowed_message_types })
  end

  def filter_by_status
    return if params[:status] == 'all'

    @conversations = @conversations.where(status: params[:status] || DEFAULT_STATUS)
  end

  def filter_by_team
    return unless @team

    @conversations = @conversations.where(team: @team)
  end

  def filter_by_labels
    return unless params[:labels]

    @conversations = @conversations.tagged_with(params[:labels], any: true)
  end

  def filter_by_source_id
    return unless params[:source_id]

    @conversations = @conversations.joins(:contact_inbox)
    @conversations = @conversations.where(contact_inboxes: { source_id: params[:source_id] })
  end

  def set_count_for_all_conversations
    [
      @conversations.assigned_to(current_user).count,
      @conversations.unassigned.count,
      @conversations.count
    ]
  end

  def current_page
    params[:page] || 1
  end

  def conversations_base_query
    @conversations.includes(
      :taggings, :inbox, { assignee: { avatar_attachment: [:blob] } }, { contact: { avatar_attachment: [:blob] } }, :team, :contact_inbox
    )
  end

  def conversations
    @conversations = conversations_base_query

    sort_by, sort_order = SORT_OPTIONS[params[:sort_by]] || SORT_OPTIONS['last_activity_at_desc']
    @conversations = @conversations.send(sort_by, sort_order)

    if params[:updated_within].present?
      @conversations.where('conversations.updated_at > ?', Time.zone.now - params[:updated_within].to_i.seconds)
    else
      @conversations.page(current_page).per(ENV.fetch('CONVERSATION_RESULTS_PER_PAGE', '25').to_i)
    end
  end

  def annotate_merged_hints(records)
    records.map do |conv|
      begin
        ci_ids = conv.contact.contact_inboxes.joins(:inbox).where(inboxes: { account_id: conv.account_id }).pluck(:inbox_id).uniq
        if ci_ids.length > 1
          conv.define_singleton_method(:is_merged) { true }
          conv.define_singleton_method(:merged_inbox_ids) { ci_ids }
        end
      rescue StandardError
        # ignore
      end
      conv
    end
  end

  # For inbox-filtered lists, make sure merged conversations report the filtered inbox_id
  # so the frontend's client-side inbox filter doesn't drop them.
  def normalize_merged_conversations_inbox!(records)
    return unless params[:inbox_id].present?
    requested_inbox_id = params[:inbox_id].to_i
    records.each do |conv|
      next unless conv.respond_to?(:is_merged) && conv.is_merged
      begin
        inbox_ids = if conv.respond_to?(:merged_inbox_ids)
          conv.merged_inbox_ids
        else
          conv.contact.contact_inboxes.joins(:inbox).where(inboxes: { account_id: conv.account_id }).pluck(:inbox_id)
        end
        next unless inbox_ids.map(&:to_i).include?(requested_inbox_id)
        conv.define_singleton_method(:inbox_id) { requested_inbox_id }
      rescue StandardError
        # ignore and leave original inbox_id
      end
    end
  end
end
ConversationFinder.prepend_mod_with('ConversationFinder')
