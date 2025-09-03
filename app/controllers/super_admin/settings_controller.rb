class SuperAdmin::SettingsController < SuperAdmin::ApplicationController
  def show; end

  def refresh
    # If Hub/Version checks are disabled, block the endpoint
    if ENV['DISABLE_CHATWOOT_HUB'] == 'true' || ENV['DISABLE_VERSION_CHECK'] == 'true'
      head :not_found and return
    end

    Internal::CheckNewVersionsJob.perform_now
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_to super_admin_settings_path, notice: 'Instance status refreshed'
    # rubocop:enable Rails/I18nLocaleTexts
  end
end
