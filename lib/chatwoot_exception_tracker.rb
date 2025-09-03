###############
# One library to capture_exception and send to the specific service.
# # e as exception, u for user and a for account (user and account are optional)
# Usage: ChatwootExceptionTracker(e, user: u, account: a).capture_exception
############

class ChatwootExceptionTracker
  def initialize(exception, user: nil, account: nil)
    @exception = exception
    @user = user
    @account = account
  end

  def capture_exception
    capture_exception_with_sentry if sentry_enabled?
    Rails.logger.error @exception
  end

  private

  def sentry_enabled?
    telemetry_disabled = ENV['DISABLE_TELEMETRY'] == 'true'
    raw_dsn = ENV['SENTRY_DSN']
    sanitized_dsn = raw_dsn.to_s.strip.sub(/\A["']/, '').sub(/["']\z/, '')
    return false if telemetry_disabled
    return false if sanitized_dsn.blank?
    # Ensure Sentry is initialized; avoid calling when no client is configured
    return false unless defined?(Sentry)
    true
  end

  def capture_exception_with_sentry
    Sentry.with_scope do |scope|
      if @account.present?
        scope.set_context('account', { id: @account.id, name: @account.name })
        scope.set_tags(account_id: @account.id)
      end

      scope.set_user(id: @user.id, email: @user.email) if @user.is_a?(User)
      Sentry.capture_exception(@exception)
    end
  end
end
