class AddPreferredInboxToConversations < ActiveRecord::Migration[7.1]
  def change
    add_column :conversations, :preferred_inbox_id, :integer
    add_index :conversations, :preferred_inbox_id
    add_foreign_key :conversations, :inboxes, column: :preferred_inbox_id
  end
end
