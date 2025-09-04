# Auto-add specified agents to all inboxes (existing and new)
# Configure via env: ANY_INBOX_AGENT_EMAILS="agent1@example.com,agent2@example.com"

Rails.application.config.to_prepare do
	emails = ENV.fetch('ANY_INBOX_AGENT_EMAILS', '').split(',').map(&:strip).reject(&:blank?)
	next if emails.blank?

	# Helper to resolve users in the current account context
	resolver = lambda do |account|
		User.joins(:account_users)
				.where(email: emails, account_users: { account_id: account.id })
				.distinct
	end

	# Backfill existing inboxes at boot
	begin
		Inbox.find_each do |inbox|
			account = inbox.account
			users = resolver.call(account)
			next if users.blank?
			missing_user_ids = users.pluck(:id) - inbox.members.pluck(:id)
			inbox.add_members(missing_user_ids) if missing_user_ids.any?
		end
	rescue => e
		Rails.logger.warn("auto_inbox_members backfill skipped: #{e.class}: #{e.message}")
	end

	# Hook into Inbox creation to add members automatically
	unless Inbox.instance_variable_defined?(:@_auto_member_after_create)
		Inbox.after_create_commit do
			emails = ENV.fetch('ANY_INBOX_AGENT_EMAILS', '').split(',').map(&:strip).reject(&:blank?)
			next if emails.blank?
			users = User.joins(:account_users)
									.where(email: emails, account_users: { account_id: account_id })
									.distinct
			add_members(users.pluck(:id)) if users.any?
		end
		Inbox.instance_variable_set(:@_auto_member_after_create, true)
	end
end

# Auto-attach selected agents to every inbox (existing and newly created)
#
# Configure desired agents via one of the env vars below:
# - AUTO_INBOX_MEMBER_EMAILS: comma-separated emails (recommended)
# - AUTO_INBOX_MEMBER_IDS: comma-separated user IDs (fallback)
# - AUTO_INBOX_MEMBERS_BACKFILL=true to backfill existing inboxes on boot
#
# Example:
#   AUTO_INBOX_MEMBER_EMAILS="agent1@acme.io, agent2@acme.io"
#   AUTO_INBOX_MEMBERS_BACKFILL="true"

module AutoInboxMembers
	module_function

	def desired_user_ids_for_account(account)
		emails = ENV.fetch('AUTO_INBOX_MEMBER_EMAILS', '').to_s.split(',').map { |e| e.strip.downcase }.reject(&:blank?)
		ids = ENV.fetch('AUTO_INBOX_MEMBER_IDS', '').to_s.split(',').map { |i| i.strip }.reject(&:blank?)

		users = []
		users += account.users.where('LOWER(email) IN (?)', emails) if emails.any?
		users += account.users.where(id: ids) if ids.any?

		users.map(&:id).uniq
	end

	def add_to_inbox(inbox)
		desired_ids = desired_user_ids_for_account(inbox.account)
		return if desired_ids.blank?

		missing = desired_ids - inbox.members.ids
		return if missing.blank?

		inbox.add_members(missing)
	rescue StandardError => e
		Rails.logger.error("AutoInboxMembers: failed to add members to inbox ##{inbox.id}: #{e.class} #{e.message}")
	end
end

# Hook: when a new inbox is created, attach desired agents automatically
Rails.application.config.to_prepare do
	next if ENV['AUTO_INBOX_MEMBER_EMAILS'].blank? && ENV['AUTO_INBOX_MEMBER_IDS'].blank?

	# Define a lightweight callback without duplicating on code reload
	unless Inbox.instance_variable_defined?(:@_auto_inbox_members_callback_added)
		Inbox.after_create_commit do
			AutoInboxMembers.add_to_inbox(self)
		end
		Inbox.instance_variable_set(:@_auto_inbox_members_callback_added, true)
	end
end

# Optional: backfill existing inboxes at boot (idempotent)
if ENV['AUTO_INBOX_MEMBERS_BACKFILL'].to_s.downcase == 'true'
	Rails.logger.info('[AutoInboxMembers] Backfilling desired members into all inboxes...')
	begin
		Inbox.find_each(batch_size: 100) { |inbox| AutoInboxMembers.add_to_inbox(inbox) }
		Rails.logger.info('[AutoInboxMembers] Backfill completed')
	rescue StandardError => e
		Rails.logger.error("[AutoInboxMembers] Backfill error: #{e.class} #{e.message}")
	end
end

