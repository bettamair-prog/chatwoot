class AddTranslationsToMessages < ActiveRecord::Migration[6.1]
  def up
    # Add a dedicated translations column
    add_column :messages, :translations, :jsonb, null: false, default: {}

    # Backfill from content_attributes.translations when present
    execute <<~SQL
      UPDATE messages
      SET translations = COALESCE((content_attributes -> 'translations')::jsonb, '{}'::jsonb)
      WHERE content_attributes IS NOT NULL;
    SQL

    # Remove the translations key from content_attributes to avoid duplication
    # content_attributes is of type JSON, so cast to jsonb for key removal, then cast back to json
    execute <<~SQL
      UPDATE messages
      SET content_attributes = COALESCE(((content_attributes::jsonb - 'translations')::json), '{}'::json)
      WHERE content_attributes IS NOT NULL
        AND content_attributes::text LIKE '%"translations"%';
    SQL
  end

  def down
    # On rollback, put translations back under content_attributes.translations
    execute <<~SQL
      UPDATE messages
      SET content_attributes = COALESCE(
        jsonb_set(
          COALESCE(content_attributes::jsonb, '{}'::jsonb),
          '{translations}',
          COALESCE(translations, '{}'::jsonb),
          true
        )::json,
        '{}'::json
      )
      WHERE translations IS NOT NULL;
    SQL

    remove_column :messages, :translations
  end
end
