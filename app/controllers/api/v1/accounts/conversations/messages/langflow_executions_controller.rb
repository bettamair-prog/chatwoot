class Api::V1::Accounts::Conversations::Messages::LangflowExecutionsController < Api::V1::Accounts::BaseController
  before_action :ensure_inbox_admin
  before_action :set_message

  def create
    result = LangflowService.new(
      message: @message,
      target_language: params[:target_language] || 'ru',
      endpoint_type: 'translate_spanish_to_russian'  # Messages are always Spanish → Russian
    ).call

    if result[:success]
      render json: { 
        success: true, 
        output: result[:output],
        original_text: @message.content
      }
    else
      render json: { 
        success: false, 
        error: result[:error] 
      }, status: :unprocessable_entity
    end
  rescue StandardError => e
    render json: { 
      success: false, 
      error: e.message 
    }, status: :internal_server_error
  end

  private

  def set_message
    @message = Current.account.messages.find(params[:message_id])
  end

  def ensure_inbox_admin
    authorize! :manage, @message.conversation.inbox
  end
end
